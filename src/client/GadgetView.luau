--!strict
-- Draws the gadgets on the track (shared/Gadgets, looks in shared/GadgetArt): cannons with
-- a dotted line showing where they'd shoot you, ropes, trampolines, boost strips, portals
-- and chasing saws. LevelView says when to build and update each one.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GadgetArt = require(ReplicatedStorage.Shared.GadgetArt)
local Config = require(ReplicatedStorage.Shared.Config)
local Gadgets = require(ReplicatedStorage.Shared.Gadgets)
local LevelArt = require(ReplicatedStorage.Shared.LevelArt)
local Track = require(ReplicatedStorage.Shared.Track)
local Types = require(ReplicatedStorage.Shared.Types)
local World = require("./World")

local GadgetView = {}

-- LevelView's part maker: pieces, where, the colour they're shades of, a name, a parent.
export type Maker = ({ LevelArt.Piece }, CFrame, Color3, string, Instance) -> { BasePart }

export type View = {
	-- `t` is run time; `state` the bike's, if there is one.
	update: (level: Track.CompiledLevel, state: Types.BikeState?, t: number) -> (),
	hit: () -> (), -- it just did something to the bike
	x: number, -- roughly where it is and how far it reaches, to skip it when out of view
	size: number,
}

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.WorldPivot = CFrame.identity
	m.Parent = parent
	return m
end

local function none() end

local AIM_DOTS = 14
local AIM_STEP = 0.09 -- seconds of flight between them

local function cannon(g: Types.CannonDef, index: number, parent: Instance, make: Maker): View
	local color = World.colors.giver
	make(GadgetArt.carriage(), CFrame.new(g.x, g.y, 0), color, "Carriage", parent)
	local barrel = model(parent, `Cannon{index}`)
	make(GadgetArt.barrel(), CFrame.identity, color, "Barrel", barrel)
	local dots: { BasePart } = {}
	for i = 1, AIM_DOTS do
		local size = 1.5 - 0.06 * i
		local made = make({ LevelArt.make.disc(0, 0, size / 2, { tone = "lit", z = 0 }) }, CFrame.identity, color, "Aim", parent)
		table.insert(dots, made[1])
	end
	local firedAt = -math.huge
	return {
		x = g.x,
		size = 110,
		hit = function()
			firedAt = os.clock()
		end,
		update = function(_, state, t)
			local a = Gadgets.aim(g, t)
			local back = 2.2 * math.exp(-(os.clock() - firedAt) * 9) -- kicks back when it fires
			barrel:PivotTo(CFrame.new(g.x, g.y, 0) * CFrame.Angles(0, 0, a) * CFrame.new(-back, 0, 0))
			local loaded = state ~= nil and state.gadget == index
			local vx, vy = g.power * math.cos(a), g.power * math.sin(a)
			for i, dot in dots do
				local s = 0.09 + i * AIM_STEP
				dot.CFrame = CFrame.new(g.x + vx * s, g.y + vy * s - Config.Physics.gravity * s * s / 2, -1)
					* CFrame.Angles(0, math.pi / 2, 0)
				dot.Transparency = if loaded then 0.1 + 0.04 * i else 0.45 + 0.03 * i
			end
		end,
	}
end

local IDLE_ROPE = 11 -- how long a rope hangs when nobody is on it

local function rope(g: Types.RopeDef, index: number, parent: Instance, make: Maker): View
	local color = World.colors.giver
	make(GadgetArt.anchor(), CFrame.new(g.x, g.y, 0), color, "Anchor", parent)
	-- The way in: from here on, holding grabs it.
	for i = 0, 10 do
		local a = math.pi + math.pi / 2 * i / 10
		local x, y = g.x + g.reach * math.cos(a), g.y + g.reach * math.sin(a)
		make({ LevelArt.make.disc(0, 0, 0.22, { tone = "main", z = -1.5, alpha = 0.4 }) }, CFrame.new(x, y, 0), color, "Reach", parent)
	end
	local cord = make({ LevelArt.make.box(0, 0, 0.32, 1, 0, { tone = "lit", z = 0 }) }, CFrame.identity, color, "Rope", parent)[1]
	local grip = model(parent, `Grip{index}`)
	make(GadgetArt.grip(), CFrame.identity, color, "Grip", grip)
	return {
		x = g.x,
		size = g.reach + 5,
		hit = none,
		update = function(_, state, t)
			local ex, ey: number
			if state and state.gadget == index then
				ex, ey = state.x, state.y
			else
				local a = 0.22 * math.sin(t * 1.8 + index)
				ex, ey = Gadgets.swingPose(g, IDLE_ROPE, a)
			end
			local dx, dy = ex - g.x, ey - g.y
			local len = math.sqrt(dx * dx + dy * dy)
			cord.Size = Vector3.new(0.32, len, 0.3)
			cord.CFrame = CFrame.new(g.x + dx / 2, g.y + dy / 2, -0.7) * CFrame.Angles(0, 0, math.atan2(dx, -dy))
			grip:PivotTo(CFrame.new(ex, ey, 0))
		end,
	}
end

local function bouncer(g: Types.BouncerDef, index: number, parent: Instance, make: Maker): View
	local len = g.x1 - g.x0
	local color = World.colors.zone
	make(GadgetArt.springs(len), CFrame.new(g.x0, g.y, 0), color, "Springs", parent)
	local mat = model(parent, `Trampoline{index}`)
	make(GadgetArt.trampoline(len), CFrame.identity, color, "Mat", mat)
	local hitAt = -math.huge
	return {
		x = (g.x0 + g.x1) / 2,
		size = len / 2 + 3,
		hit = function()
			hitAt = os.clock()
		end,
		update = function()
			local since = os.clock() - hitAt
			local give = if since < 1 then -1.9 * math.exp(-since * 6) * math.cos(since * 26) else 0
			mat:PivotTo(CFrame.new(g.x0, g.y + give, 0))
		end,
	}
end

local function booster(g: Types.BoosterDef, _: number, parent: Instance, make: Maker): View
	local len = g.x1 - g.x0
	local color = World.colors.giver
	make(GadgetArt.strip(len), CFrame.new(g.x0, g.y, 0), color, "BoostStrip", parent)
	local n = math.floor(len / 8)
	local chevrons: { { BasePart } } = {}
	for i = 1, n do
		table.insert(chevrons, make(GadgetArt.chevron(2.2), CFrame.new(g.x0 + (i - 0.5) / n * len, g.y + 3, 0), color, "BoostMark", parent))
	end
	return {
		x = (g.x0 + g.x1) / 2,
		size = len / 2,
		hit = none,
		update = function()
			-- A light runs along them.
			for i, parts in chevrons do
				local u = (os.clock() * 1.8 - i / n) % 1
				for _, p in parts do
					p.Transparency = 0.1 + 0.7 * u
				end
			end
		end,
	}
end

local function portal(g: Types.PortalDef, index: number, parent: Instance, make: Maker): View
	local color = World.colors.giver
	local rings: { Model } = {}
	local at = { { g.x, g.y }, { g.toX, g.toY } }
	for i, p in at do
		-- The way out is only as big as the ride needs.
		local r = if i == 1 then g.r else math.min(g.r, 7)
		make(GadgetArt.hole(r), CFrame.new(p[1], p[2], 0), color, "PortalHole", parent)
		local ring = model(parent, `Portal{index}`)
		make(GadgetArt.ring(r), CFrame.identity, color, "PortalRing", ring)
		table.insert(rings, ring)
	end
	-- Dots from one to the other, and a mark for which way you come out.
	local dx, dy = g.toX - g.x, g.toY - g.y
	local dots = math.floor(math.sqrt(dx * dx + dy * dy) / 7)
	for i = 2, dots - 2 do
		local u = i / dots
		make({ LevelArt.make.disc(0, 0, 0.3, { tone = "main", z = -2.5, alpha = 0.35 }) }, CFrame.new(g.x + dx * u, g.y + dy * u, 0), color, "PortalPath", parent)
	end
	for i = 1, 2 do
		local far = 8 + i * 3.4
		local where = CFrame.new(g.toX + math.cos(g.angle) * far, g.toY + math.sin(g.angle) * far, 0) * CFrame.Angles(0, 0, g.angle)
		make(GadgetArt.chevron(1.8), where, color, "PortalWay", parent)
	end
	local usedAt = -math.huge
	return {
		x = (g.x + g.toX) / 2,
		size = math.abs(dx) / 2 + g.r + 14,
		hit = function()
			usedAt = os.clock()
		end,
		update = function()
			-- They turn faster for a moment when you go through.
			local spin = os.clock() * 1.6 - 5 * math.exp(-(os.clock() - usedAt) * 3)
			for i, ring in rings do
				local p = at[i]
				ring:PivotTo(CFrame.new(p[1], p[2], 0) * CFrame.Angles(0, 0, if i == 1 then -spin else spin))
			end
		end,
	}
end

local AWAY = CFrame.new(0, -5000, 0)

local function chaser(g: Types.ChaserDef, index: number, parent: Instance, make: Maker): View
	local saw = model(parent, `Chaser{index}`)
	make(LevelArt.saw(g.r, -5), CFrame.identity, World.colors.hazardMoving, "Hazard", saw)
	saw:PivotTo(AWAY)
	return {
		x = 0,
		size = math.huge,
		hit = none,
		update = function(level, state, t)
			local start = if state then Gadgets.chaseStart(state.chases, index) else nil
			local x: number?, y = nil, 0
			if start then
				x, y = Gadgets.chaserPose(level, g, t - start * Config.DT)
			end
			saw:PivotTo(if x then CFrame.new(x, y, 0) * CFrame.Angles(0, 0, -5 * t) else AWAY)
		end,
	}
end

function GadgetView.build(g: Types.GadgetDef, index: number, parent: Instance, make: Maker): View
	if g.kind == "cannon" then
		return cannon(g, index, parent, make)
	elseif g.kind == "rope" then
		return rope(g, index, parent, make)
	elseif g.kind == "bouncer" then
		return bouncer(g, index, parent, make)
	elseif g.kind == "booster" then
		return booster(g, index, parent, make)
	elseif g.kind == "portal" then
		return portal(g, index, parent, make)
	end
	return chaser(g, index, parent, make)
end

return GadgetView
