--!strict
-- Simple but tricky sections for infinite mode: hardly anything moves, and what to do is
-- plain to see, but riding flat out mostly goes wrong: ease off, or let go at the right
-- moment. Nothing here can trap a slow rider either: every steep climb is a curve, where
-- the throttle beats gravity. The first three set pieces come from sketches.

local LevelKit = require("./LevelKit")

type Kit = LevelKit.Kit
type Chunk = { name: string, tier: number, drops: boolean?, fussy: boolean?, settled: boolean?, still: boolean?, often: number?, build: (Kit) -> () }

-- Pull the camera back from x0 to x1, so what's coming can be read in time to ease off.
local function view(k: Kit, x0: number, x1: number, distance: number, lower: number?)
	table.insert(k.cameraZones, { x0 = x0, x1 = x1, distance = distance, lower = lower })
end

-- A row of floor spikes centred `offset` ahead, `dy` from the cursor.
local function spikesAt(k: Kit, offset: number, dy: number, count: number)
	for i = 0, count - 1 do
		table.insert(k.spikes, { x = k.x + offset + (i - (count - 1) / 2) * 6, y = k.y + dy, w = 6, h = 4 })
	end
end

-- Sketch 1: up a steep ramp into a hook that throws you back the way you came, onto a
-- ledge with a wall behind it. Turn upright, roll back down the wall, then leap (or phase) off the ledge and over
-- the spikes.
local function hook(k: Kit)
	local x0 = k.x
	LevelKit.bends(k, { { r = 26, degrees = 75 }, { line = 6 } })
	LevelKit.floating(k, 10, 13, 80, { { r = 15, degrees = 125 } })
	LevelKit.floating(k, -42, 29, -87, { { line = 6 }, { r = 16, degrees = 87 }, { line = 20 } })
	LevelKit.giver(k, -22, 9.5)
	-- The way off the ledge, along the arc of the jump.
	for i = 0, 4 do
		local along = i * 9
		local fall = 0.0085
		table.insert(k.arrows, {
			x = k.x - 12 + along,
			y = k.y + 10 - fall * math.max(0, along - 8) ^ 2,
			angle = -math.atan(2 * fall * math.max(0, along - 8)),
		})
	end
	view(k, x0 - 20, k.x + 60, 130)
	LevelKit.pit(k, 52, 40, -24)
	LevelKit.landing(k, 60, 30)
	LevelKit.flat(k, 120)
end

-- Sketch 2: sharp peaks with spikes in the dips and a little shelf on the way down each.
local function shelfPeaks(k: Kit, count: number, rise: number)
	local x0 = k.x
	local steep = 50
	local run = rise / math.tan(math.rad(steep))
	for i = 1, count do
		LevelKit.bends(k, { { r = 8, degrees = steep }, { line = (rise - 8 * (1 - math.cos(math.rad(steep)))) / math.sin(math.rad(steep)) } })
		if i < count then
			LevelKit.floating(k, run * 0.42, -rise * 0.42, -steep, { { r = 9, degrees = steep + 12 }, { line = 6 } })
			LevelKit.flat(k, run, -rise)
			-- Past three peaks the dips are open pits: phasing over a row of spikes that long
			-- wouldn't be fair (see tests/helpers/Fairness).
			if count > 3 then
				LevelKit.pit(k, 14, 8)
			else
				spikesAt(k, 7, 0, 2)
				LevelKit.flat(k, 14)
			end
		else
			LevelKit.flat(k, run, -rise)
		end
	end
	view(k, x0 - 40, k.x, 115)
end

-- Sketch 3: over a hill into a deep dip and up a lip, with a bar hanging past the edge.
local function hangingBar(k: Kit)
	local x0 = k.x
	LevelKit.bends(k, {
		{ r = 40, degrees = 20 },
		{ r = 34, degrees = -66 },
		{ line = 14 },
		{ r = 24, degrees = 98 },
		{ line = 12 },
	})
	LevelKit.flat(k, 12, 9)
	LevelKit.obstacle(k, 22, 17, { kind = "bar", hx = 7, hy = 0.7, angle = math.pi / 2 })
	LevelKit.gap(k, 1, -26)
	LevelKit.flat(k, 150, -14)
	view(k, x0 - 60, k.x - 90, 140, 8)
end

-- A bar lies across the top of the jump: flat out you fly up into it, so ease off and hop
-- under.
local function lowBridge(k: Kit)
	view(k, k.x - 80, k.x + 110, 120)
	LevelKit.kicker(k, 45, 12)
	LevelKit.obstacle(k, 34, 12, { kind = "bar", hx = 10, hy = 0.7, angle = 0 })
	LevelKit.pit(k, 44, 30, -8)
	LevelKit.landing(k, 60, 14)
end

-- A short island to land on: flat out you sail right over it into the next pit.
local function shortIsland(k: Kit)
	view(k, k.x - 80, k.x + 190, 120)
	LevelKit.kicker(k, 45, 13)
	LevelKit.pit(k, 38, 30, -8)
	LevelKit.flat(k, 26)
	LevelKit.kicker(k, 20, 4)
	LevelKit.pit(k, 48, 30, -10)
	LevelKit.landing(k, 60, 16)
end

-- Little ramps over narrow spike pits, close together.
local function notches(k: Kit, count: number)
	for _ = 1, count do
		LevelKit.flat(k, 26)
		LevelKit.flat(k, 14, 3)
		LevelKit.pit(k, 16, 12, -3)
	end
end

-- These come up this many times as often as other sections of their tier.
local OFTEN = 2.5

return {
	{
		name = "notches",
		tier = 1,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 10)
			notches(k, 3)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "low bridge",
		tier = 2,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 90)
			lowBridge(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "shelf peaks",
		tier = 3,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			shelfPeaks(k, 3, 24)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "hanging bar",
		tier = 3,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 50)
			hangingBar(k)
			LevelKit.flat(k, 40)
		end,
	},
	{
		name = "short island",
		tier = 3,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 90)
			shortIsland(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "hook",
		tier = 4,
		fussy = true,
		still = true,
		settled = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			hook(k)
		end,
	},
	{
		name = "two islands",
		tier = 4,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 90)
			shortIsland(k)
			LevelKit.flat(k, 70)
			shortIsland(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "four shelf peaks",
		tier = 5,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			shelfPeaks(k, 4, 28)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "hook to island",
		tier = 5,
		fussy = true,
		still = true,
		settled = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 60)
			hook(k)
			shortIsland(k)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "under and over",
		tier = 6,
		drops = true,
		fussy = true,
		still = true,
		often = OFTEN,
		build = function(k)
			LevelKit.flat(k, 80)
			lowBridge(k)
			LevelKit.flat(k, 60)
			shortIsland(k)
			LevelKit.flat(k, 50)
			hangingBar(k)
			LevelKit.flat(k, 40)
		end,
	},
} :: { Chunk }
