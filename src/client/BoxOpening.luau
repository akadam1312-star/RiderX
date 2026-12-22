--!strict
-- Loot box opening: a full-screen 3D box you tap to open. Each tap shakes it harder
-- and makes its seams glow brighter, shifting towards the colour of what is inside.
-- The rarer the prize, the more taps it takes and the bigger the shake, flash, light
-- rays and sparks when it bursts (legendary steps through blue, purple, then gold).
-- The server already picked and banked the reward; this only shows it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BikeView = require("./BikeView")
local Motion = require("./Motion")
local Progression = require(ReplicatedStorage.Shared.Progression)
local Theme = require("./Theme")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)

local BoxOpening = {}

local FONT = Enum.Font.GothamBlack
local BOX_DARK = Color3.fromRGB(14, 16, 22)
local BOX_TRIM = Color3.fromRGB(120, 130, 140)
local SHARD_COLOR = Theme.shard

-- How hard the box is to crack and how big it goes, per prize tier.
-- Tier 0 = shards, 1 = common, 2 = rare, 3 = epic, 4 = legendary.
local TAPS = { [0] = 2, 2, 3, 4, 5 }
local RAYS = { [0] = 0, 4, 6, 10, 16 }

local DROP_TIME = 0.4 -- seconds the box takes to fall into view

type Tier = number

local queue: { Progression.Reward } = {}
local playing = false

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function tierOf(reward: Progression.Reward): (Tier, Color3, string, string)
	if reward.kind == "shards" then
		return 0, SHARD_COLOR, `+{reward.amount} SHARDS`, "SHARDS"
	end
	local v = Vehicles.get(reward.id)
	if not v then
		return 0, SHARD_COLOR, reward.id, ""
	end
	local tier = (table.find(Vehicles.RARITY_ORDER, v.rarity) or 1) :: number
	return tier, rgb(Vehicles.RARITY_COLORS[v.rarity]), v.name, string.upper(v.rarity)
end

-- The seam colour after `tap` of `taps` taps: white at first, ending on the prize
-- colour. Legendary teases through the lower rarities on its way up.
local function seamColor(tier: Tier, color: Color3, tap: number, taps: number): Color3
	local white = Color3.fromRGB(235, 240, 245)
	if tap <= 0 then
		return white
	end
	if tier == 4 then
		local steps = { Vehicles.RARITY_COLORS.Rare, Vehicles.RARITY_COLORS.Epic, Vehicles.RARITY_COLORS.Legendary }
		local i = math.clamp(math.ceil(tap / taps * 3), 1, 3)
		return rgb(steps[i])
	end
	return white:Lerp(color, tap / taps)
end

-- Validates the server's reward payload.
function BoxOpening.parse(value: unknown): Progression.Reward?
	if typeof(value) ~= "table" then
		return nil
	end
	local t = value :: any
	if t.kind == "shards" and type(t.amount) == "number" and t.amount > 0 and t.amount < 1e6 then
		return { kind = "shards", amount = math.floor(t.amount) }
	end
	if t.kind == "ride" and type(t.id) == "string" and Vehicles.get(t.id) then
		return { kind = "ride", id = t.id }
	end
	return nil
end

local function part(parent: Instance, size: Vector3, color: Color3, neon: boolean): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.Size = size
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

type Piece = { part: Part, offset: CFrame }

-- A chunky crate: dark body, neon edges, a lid with trim, a glowing seam and a
-- diamond emblem on the front. Pieces are posed relative to the box centre.
local function buildBox(parent: Instance): ({ Piece }, { Piece }, { Part })
	local body: { Piece } = {}
	local lid: { Piece } = {}
	local glows: { Part } = {}
	local function add(list: { Piece }, size: Vector3, color: Color3, neon: boolean, offset: CFrame): Part
		local p = part(parent, size, color, neon)
		table.insert(list, { part = p, offset = offset })
		return p
	end
	local W, H, E = 4, 2.6, 0.18
	add(body, Vector3.new(W, H, W), BOX_DARK, false, CFrame.new(0, -0.3, 0))
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			table.insert(
				glows,
				add(body, Vector3.new(E, H, E), BOX_TRIM, true, CFrame.new(sx * W / 2, -0.3, sz * W / 2))
			)
		end
	end
	for _, s in { -1, 1 } do
		add(body, Vector3.new(W + E, E, E), BOX_TRIM, true, CFrame.new(0, -0.3 - H / 2, s * W / 2))
		add(body, Vector3.new(E, E, W + E), BOX_TRIM, true, CFrame.new(s * W / 2, -0.3 - H / 2, 0))
	end
	-- The seam just under the lid: this is what glows up with each tap.
	table.insert(glows, add(body, Vector3.new(W + 0.08, 0.14, W + 0.08), BOX_TRIM, true, CFrame.new(0, 0.98, 0)))
	-- Front emblem: a diamond.
	table.insert(
		glows,
		add(body, Vector3.new(0.9, 0.9, 0.1), BOX_TRIM, true, CFrame.new(0, -0.3, W / 2 + 0.06) * CFrame.Angles(0, 0, math.pi / 4))
	)
	add(body, Vector3.new(0.5, 0.5, 0.12), BOX_DARK, false, CFrame.new(0, -0.3, W / 2 + 0.08) * CFrame.Angles(0, 0, math.pi / 4))

	add(lid, Vector3.new(W + 0.3, 0.6, W + 0.3), BOX_DARK, false, CFrame.new(0, 1.35, 0))
	for _, s in { -1, 1 } do
		table.insert(glows, add(lid, Vector3.new(W + 0.4, 0.12, 0.12), BOX_TRIM, true, CFrame.new(0, 1.66, s * (W + 0.3) / 2)))
		table.insert(glows, add(lid, Vector3.new(0.12, 0.12, W + 0.4), BOX_TRIM, true, CFrame.new(s * (W + 0.3) / 2, 1.66, 0)))
	end
	add(lid, Vector3.new(0.5, 0.35, 1.6), BOX_TRIM, false, CFrame.new(0, 1.82, 0))
	return body, lid, glows
end

local function label(parent: Instance, value: string, size: UDim2, pos: UDim2, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Size = size
	l.Position = pos
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = color
	l.Text = value
	l.ZIndex = 5
	l.Parent = parent
	return l
end

local function tween(inst: Instance, seconds: number, goal: { [string]: any }, style: any?)
	TweenService:Create(inst, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
		:Play()
end

local function playOne(reward: Progression.Reward, onDone: () -> ())
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		onDone()
		return
	end
	local tier, color, prizeName, rarityName = tierOf(reward)
	local taps = TAPS[tier] or 2
	local intensity = tier / 4

	local gui = Instance.new("ScreenGui")
	gui.Name = "BoxOpening"
	gui.DisplayOrder = 25
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	local shade = Instance.new("TextButton")
	shade.Name = "Tap"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 1
	shade.AutoButtonColor = false
	shade.Text = ""
	shade.Parent = gui
	tween(shade, 0.3, { BackgroundTransparency = 0.25 })

	local fx = Instance.new("Frame")
	fx.Name = "Fx"
	fx.Size = UDim2.fromScale(1, 1)
	fx.BackgroundTransparency = 1
	fx.ZIndex = 2
	fx.Parent = gui

	local viewport = Instance.new("ViewportFrame")
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.Position = UDim2.fromScale(0.5, 0.47)
	viewport.Size = UDim2.fromScale(0.6, 0.6)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(120, 120, 135)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-0.5, -1, -0.6)
	viewport.ZIndex = 3
	viewport.Parent = gui
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1.4
	aspect.Parent = viewport
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 34
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 4.5, 13), Vector3.new(0, 0.2, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local body, lid, glows = buildBox(world)
	local hint = label(gui, "TAP TO OPEN", UDim2.fromScale(0.4, 0.05), UDim2.fromScale(0.5, 0.86), Theme.text)
	local title = label(gui, "LOOT BOX", UDim2.fromScale(0.4, 0.06), UDim2.fromScale(0.5, 0.12), Theme.text)

	Motion.pop(title, 0.3)
	local hintPulse = Motion.loop(Motion.scaleOf(hint), 0.6, { Scale = 1.08 })
	if not Motion.reduced() then
		hintPulse:Play()
	end

	local tap = 0
	local dropped = Motion.reduced() -- the box falls in from above first
	local shake = 0 -- current shake strength (studs), decays
	local rumble = 0 -- constant shake that builds for rare prizes
	local glowLevel = 0
	local t = 0
	local opened = false
	local lidT = -1 -- time since the lid flew off
	local closable = false
	local finished = false
	local prize: BikeView.BikeView? = nil

	local function setGlow(c: Color3, level: number)
		local base = BOX_TRIM:Lerp(c, math.clamp(level, 0, 1))
		for _, g in glows do
			g.Color = base
		end
	end

	local function spark(n: number, size: number, speed: number, life: number)
		for _ = 1, n do
			local s = Instance.new("Frame")
			s.AnchorPoint = Vector2.new(0.5, 0.5)
			s.Position = UDim2.fromScale(0.5, 0.45)
			local px = size * (0.6 + math.random() * 0.8)
			s.Size = UDim2.fromOffset(px, px)
			s.Rotation = math.random(0, 90)
			s.BorderSizePixel = 0
			s.BackgroundColor3 = if math.random() < 0.3 then Color3.new(1, 1, 1) else color
			s.ZIndex = 4
			s.Parent = fx
			local a = math.random() * math.pi * 2
			local d = speed * (0.5 + math.random() * 0.7)
			tween(s, life, {
				Position = UDim2.new(0.5, math.cos(a) * d, 0.45, math.sin(a) * d),
				BackgroundTransparency = 1,
				Rotation = s.Rotation + math.random(-180, 180),
			})
			task.delay(life, function()
				s:Destroy()
			end)
		end
	end

	local function flash(c: Color3, from: number, seconds: number)
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = c
		f.BackgroundTransparency = from
		f.ZIndex = 6
		f.Parent = gui
		tween(f, seconds, { BackgroundTransparency = 1 })
		task.delay(seconds, function()
			f:Destroy()
		end)
	end

	-- Slow-spinning light rays behind the prize; more and brighter for rarer prizes.
	local rays = Instance.new("Frame")
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.fromScale(0.5, 0.45)
	rays.Size = UDim2.fromScale(1, 1)
	rays.BackgroundTransparency = 1
	rays.Visible = false
	rays.ZIndex = 2
	rays.Parent = fx
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = rays
	local rayCount = RAYS[tier] or 0
	for i = 1, rayCount do
		local r = Instance.new("Frame")
		r.AnchorPoint = Vector2.new(0.5, 0.5)
		r.Position = UDim2.fromScale(0.5, 0.5)
		r.Size = UDim2.fromScale(0.05 + 0.02 * tier, 1.6)
		r.Rotation = (i - 1) * 180 / rayCount
		r.BorderSizePixel = 0
		r.BackgroundColor3 = color
		r.BackgroundTransparency = 0.85 - 0.08 * tier
		r.ZIndex = 2
		r.Parent = rays
		local grad = Instance.new("UIGradient")
		grad.Rotation = 90
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		grad.Parent = r
	end

	local function reveal()
		for _, p in body do
			p.part:Destroy()
		end
		hint.Text = ""
		title.Text = ""
		if reward.kind == "ride" then
			local view = BikeView.new(false, reward.id, world)
			BikeView.placeStatic(view, CFrame.new(0, 0.3, 0))
			prize = view
			camera.FieldOfView = 70
			camera.CFrame = CFrame.lookAt(Vector3.new(0, 0.9, 15), Vector3.new(0, 0.9, 0))
			tween(camera, 0.35 + 0.1 * tier, { FieldOfView = 30 }, Enum.EasingStyle.Back)
		else
			local big = label(gui, prizeName, UDim2.fromScale(0.5, 0.14), UDim2.fromScale(0.5, 0.45), color)
			big.Size = UDim2.fromScale(0.1, 0.03)
			tween(big, 0.35, { Size = UDim2.fromScale(0.5, 0.14) }, Enum.EasingStyle.Back)
		end
		rays.Visible = rayCount > 0
		local name = label(gui, if reward.kind == "ride" then prizeName else "", UDim2.fromScale(0.5, 0.07), UDim2.fromScale(0.5, 0.74), Theme.text)
		local rar = label(gui, rarityName, UDim2.fromScale(0.3, 0.045), UDim2.fromScale(0.5, 0.8), color)
		name.TextTransparency = 1
		rar.TextTransparency = 1
		tween(name, 0.3, { TextTransparency = 0 })
		tween(rar, 0.3, { TextTransparency = 0 })
		task.delay(0.7, function()
			hint.Text = "TAP TO CLOSE"
			closable = true
		end)
	end

	local function burst()
		opened = true
		lidT = 0
		hint.Text = ""
		-- Legendary gets a white impact frame before the colour flash.
		if tier >= 4 then
			flash(Color3.new(1, 1, 1), 0, 0.12)
		end
		flash(color, 0.75 - 0.6 * intensity, 0.25 + 0.4 * intensity)
		spark(6 + 10 * tier, 8 + 3 * tier, 180 + 120 * tier, 0.5 + 0.2 * tier)
		shake = 0.15 + 0.6 * intensity
		rumble = 0
		task.delay(0.25 + 0.1 * tier, reveal)
	end

	local conn: RBXScriptConnection
	local function close()
		if finished then
			return
		end
		finished = true
		conn:Disconnect()
		hintPulse:Cancel()
		local p = prize
		if p then
			BikeView.destroy(p)
		end
		gui:Destroy()
		onDone()
	end

	shade.Activated:Connect(function()
		if closable then
			close()
			return
		end
		if opened then
			return
		end
		tap += 1
		local k = tap / taps
		glowLevel = k
		setGlow(seamColor(tier, color, tap, taps), 0.5 + 0.5 * k)
		if tap >= taps then
			burst()
			return
		end
		shake = (0.08 + 0.25 * intensity) * (0.5 + k)
		rumble = if tier >= 2 then 0.03 * tier * k else 0
		spark(2 + tier * tap, 5 + tier, 60 + 40 * tier * k, 0.35)
		if tier >= 3 then
			flash(seamColor(tier, color, tap, taps), 0.93 - 0.04 * tap, 0.15)
		end
		title.Text = string.rep("!", tap)
		Motion.pop(title, 1.4 + 0.2 * tap)
	end)

	conn = RunService.RenderStepped:Connect(function(dt)
		t += dt
		shake = math.max(0, shake - dt * (1.2 + shake * 3))
		local height = 0
		if not dropped then
			local left = math.max(0, 1 - t / DROP_TIME)
			height = 9 * (1 - (1 - left) * (1 - left)) -- falls faster and faster
			if left <= 0 then
				dropped = true
				shake = math.max(shake, 0.22)
				spark(8, 5, 160, 0.4)
			end
		end
		local s = shake + rumble
		local jitter = Vector3.new((math.random() - 0.5) * s, (math.random() - 0.5) * s * 0.6, (math.random() - 0.5) * s)
		local spin = CFrame.Angles(0, 0.45 + math.sin(t * 0.7) * 0.25, 0)
		local tilt = CFrame.Angles(0, 0, (math.random() - 0.5) * s * 0.4)
		local base = CFrame.new(Vector3.new(0, height + math.sin(t * 2) * 0.12, 0) + jitter) * spin * tilt
		for _, p in body do
			p.part.CFrame = base * p.offset
		end
		if lidT >= 0 then
			lidT += dt
			local up = 12 * lidT + 0.5 * 20 * lidT * lidT * (0.5 + intensity)
			local lidCf = base
				* CFrame.new(1.5 * lidT, 1.35 + up, -1 * lidT)
				* CFrame.Angles(lidT * 6, lidT * 3, lidT * 4)
				* CFrame.new(0, -1.35, 0)
			for _, p in lid do
				p.part.CFrame = lidCf * p.offset
			end
			if lidT > 1.2 then
				for _, p in lid do
					p.part:Destroy()
				end
				lid = {}
				lidT = -1
			end
		elseif not opened then
			for _, p in lid do
				p.part.CFrame = base * p.offset
			end
		end
		-- Seams pulse while waiting for the next tap.
		if not opened and tap > 0 then
			local pulse = 0.5 + 0.5 * math.sin(t * (4 + 3 * glowLevel))
			setGlow(seamColor(tier, color, tap, taps), 0.55 + 0.45 * glowLevel * pulse)
		end
		if rays.Visible then
			rays.Rotation += dt * (12 + 6 * tier)
		end
		local p = prize
		if p then
			BikeView.placeStatic(p, CFrame.new(0, 0.3 + math.sin(t * 2.2) * 0.12, 0))
		end
	end)
end

local function pump()
	if playing then
		return
	end
	local nextReward = table.remove(queue, 1)
	if not nextReward then
		return
	end
	playing = true
	playOne(nextReward, function()
		playing = false
		pump()
	end)
end

-- Shows a box opening for `reward`; several in a row play one after another.
function BoxOpening.play(reward: Progression.Reward)
	table.insert(queue, reward)
	pump()
end

function BoxOpening.isOpen(): boolean
	return playing
end

return BoxOpening
