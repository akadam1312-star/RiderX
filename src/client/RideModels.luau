--!strict
-- Turns the smooth rides (shared/RideMesh) into MeshParts.
--
-- A ride is worked out on the player's own machine the first time it is needed, a few
-- milliseconds a frame so nothing stutters, and kept as templates to clone from. Until it is
-- ready, and wherever Roblox won't let a game make meshes, client/BikeView shows the blocky
-- version instead. In a published game that needs "Allow Mesh / Image APIs" switched on
-- (Game Settings, Security).

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Graphics = require("./Graphics")
local MeshKit = require(ReplicatedStorage.Shared.MeshKit)
local RideMesh = require(ReplicatedStorage.Shared.RideMesh)
local Theme = require("./Theme")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

export type Piece = {
	template: MeshPart,
	at: Vector3,
	size: Vector3,
	glass: boolean,
	lit: boolean,
	neck: Vector2?,
	room: Vehicles.Room?,
	wheel: number?,
	turned: boolean,
}
export type Kit = { pieces: { Piece }, colors: { Color3 } } -- `colors`: its main paints, for crash splinters

local RideModels = {}

local BUDGET = 0.004 -- seconds of work a frame
local BUDGET_WINDOWS = 0.009 -- the same while a panel full of rides is open
local GLASS = 0.66 -- how see-through windows are
local MOST_FAILURES = 2 -- after this many rides couldn't be made, stop trying

local kits: { [string]: Kit } = {}
local waiting: { string } = {} -- rides to make, first come first served
local asked: { [string]: boolean } = {}
local working = false
local failures = 0
local hurryUntil = 0 -- os.clock() until which it may take more of each frame
local idle = false -- in the menu: nothing else needs the time
local urgent: { [string]: boolean } = {} -- needed out on the track; the others wait for a menu or a panel

local function toColor(c: MeshKit.Rgb): Color3
	return Color3.new(math.clamp(c[1], 0, 1), math.clamp(c[2], 0, 1), math.clamp(c[3], 0, 1))
end

-- One mesh as a MeshPart. Errors if Roblox won't make it.
function RideModels.makePart(mesh: MeshKit.Mesh, rest: () -> ()): MeshPart
	local editable = AssetService:CreateEditableMesh()
	if not editable then
		error("no memory left for meshes")
	end
	local points = table.create(#mesh.pos // 3) :: { number }
	local tones = table.create(#mesh.pos // 3) :: { number }
	-- Neighbouring points often share a colour, so each is only added once.
	local known: { [number]: number } = {}
	local pos, col, tri = mesh.pos, mesh.col, mesh.tri
	for i = 1, #pos, 3 do
		if i % 768 == 1 then
			rest()
		end
		table.insert(points, editable:AddVertex(Vector3.new(pos[i], pos[i + 1], pos[i + 2])))
		local r = math.round(math.clamp(col[i], 0, 1) * 255)
		local g = math.round(math.clamp(col[i + 1], 0, 1) * 255)
		local b = math.round(math.clamp(col[i + 2], 0, 1) * 255)
		local key = r * 65536 + g * 256 + b
		local tone = known[key]
		if not tone then
			tone = editable:AddColor(Color3.fromRGB(r, g, b), 1)
			known[key] = tone
		end
		table.insert(tones, tone)
	end
	for i = 1, #tri, 3 do
		if i % 768 == 1 then
			rest()
		end
		local a, b, c = tri[i], tri[i + 1], tri[i + 2]
		local face = editable:AddTriangle(points[a], points[b], points[c])
		editable:SetFaceColors(face, { tones[a], tones[b], tones[c] })
	end
	local options = {
		CollisionFidelity = Enum.CollisionFidelity.Box,
		RenderFidelity = Enum.RenderFidelity.Precise,
	}
	-- A finished copy takes far less memory than one that can still be edited.
	local ok, result, content = pcall(function()
		return AssetService:CreateDataModelContentAsync(Content.fromObject(editable))
	end)
	if ok and result == Enum.CreateContentResult.Success then
		local part = AssetService:CreateMeshPartAsync(content, options)
		editable:Destroy()
		return part
	end
	return AssetService:CreateMeshPartAsync(Content.fromObject(editable), options)
end

-- Only there to be seen, and glowing by itself.
function RideModels.dress(part: MeshPart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon -- the light on it is in its colours
	part.Color = Color3.new(1, 1, 1)
end

local function makeKit(spec: Vehicles.Vehicle): Kit
	local started = os.clock()
	local function rest()
		if os.clock() - started > (if os.clock() < hurryUntil then BUDGET_WINDOWS else BUDGET) then
			task.wait()
			started = os.clock()
		end
	end
	local palette = RideMesh.palette(spec)
	local rims = spec.rims
	local rim: MeshKit.Rgb = if rims
		then { rims[1] / 255, rims[2] / 255, rims[3] / 255 }
		else { Theme.wheel.R, Theme.wheel.G, Theme.wheel.B }
	local kit: Kit = {
		pieces = {},
		colors = { toColor(palette.body), toColor(palette.shade), toColor(palette.accent), toColor(palette.dark) },
	}
	local made: { [MeshKit.Mesh]: MeshPart } = {} -- wheels share theirs
	for _, p in RideMesh.build(spec, palette, rim, rest) do
		local size = Vector3.new(p.size[1], p.size[2], p.size[3])
		local template = made[p.mesh]
		if not template then
			template = RideModels.makePart(p.mesh, rest)
			RideModels.dress(template)
			template.Transparency = if p.glass then GLASS else 0
			template.Size = size
			made[p.mesh] = template
		end
		local neck = p.neck
		table.insert(kit.pieces, {
			template = template,
			at = Vector3.new(p.x, p.y, p.z),
			size = size,
			glass = p.glass,
			lit = p.lit == true,
			neck = if neck then Vector2.new(neck[1], neck[2]) else nil,
			room = p.room,
			wheel = p.wheel,
			turned = p.turned == true,
		})
	end
	return kit
end

local function work()
	if working then
		return
	end
	working = true
	task.spawn(function()
		while #waiting > 0 and failures < MOST_FAILURES do
			-- What the track needs first; the rest only while someone may be looking at windows.
			local at = if idle or os.clock() < hurryUntil then 1 else nil
			for i, id in waiting do
				if urgent[id] then
					at = i
					break
				end
			end
			if not at then
				break
			end
			local id = table.remove(waiting, at) :: string
			local spec = Vehicles.get(id)
			if spec then
				local ok, result = pcall(makeKit, spec)
				if ok then
					kits[id] = result :: Kit
					failures = 0
				else
					failures += 1
					warn(`Smooth model of {id} not made, showing the simple one: {result}`)
					if failures >= MOST_FAILURES then
						warn('Turn on "Allow Mesh / Image APIs" in Game Settings, Security, to see the smooth rides.')
					end
				end
			end
		end
		working = false
	end)
end

-- The finished ride, if it has been made.
function RideModels.get(id: string): Kit?
	return kits[id]
end

-- Start making a ride if that hasn't been done. `soon` puts it before the others waiting.
function RideModels.load(id: string, soon: boolean?)
	if kits[id] or failures >= MOST_FAILURES then
		return
	end
	if soon then
		urgent[id] = true
	end
	if asked[id] then
		local at = if soon then table.find(waiting, id) else nil
		if at then
			table.remove(waiting, at)
			table.insert(waiting, 1, id)
		end
		work()
		return
	end
	asked[id] = true
	table.insert(waiting, if soon then 1 else #waiting + 1, id)
	work()
end

-- The menu is open (or has closed): use the time to make every ride the shop shows, so they
-- are ready when it opens.
function RideModels.setIdle(value: boolean)
	idle = value
	if not value or failures >= MOST_FAILURES or not RideModels.inWindows() then
		return
	end
	for _, v in Vehicles.LIST do
		if v.rarity ~= "Secret" and not asked[v.id] then
			asked[v.id] = true
			table.insert(waiting, v.id)
		end
	end
	work()
end

-- A panel is showing windows with these rides: make the ones that aren't ready first, in this
-- order, and faster than while riding. Call it every frame the panel is open.
function RideModels.show(ids: { string })
	if failures >= MOST_FAILURES or not RideModels.inWindows() then
		return
	end
	hurryUntil = os.clock() + 0.25
	local place = 1
	for _, id in ids do
		if kits[id] then
			continue
		end
		local at = table.find(waiting, id)
		if at then
			if at ~= place then
				table.remove(waiting, at)
				table.insert(waiting, place, id)
			end
			place += 1
		elseif not asked[id] then
			asked[id] = true
			table.insert(waiting, place, id)
			place += 1
		end
	end
	work()
end

-- Are the little windows in the shop and the inventory smooth too? There can be dozens at
-- once, which is too much for a phone.
function RideModels.inWindows(): boolean
	return not Graphics.isLow() and (UserInputService.KeyboardEnabled or not UserInputService.TouchEnabled)
end

return RideModels
