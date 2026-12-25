--!strict
-- The hard sections of infinite mode. Tier 5 is cut from levels 21-30 and takes over
-- around 70 points; tier 6 is cut from the hardest daily levels (The Tower, Green Light,
-- Heavy Light, Domino, Saw Loops) and takes over around 150. You reach each one at a
-- different moment every run, so everything here has to be passable whenever you arrive.

local LevelKit = require("./LevelKit")

type Kit = LevelKit.Kit
type Chunk = { name: string, tier: number, drops: boolean?, fussy: boolean?, settled: boolean?, still: boolean?, build: (Kit) -> () }

local TAU = 2 * math.pi

local function saw(k: Kit, offset: number, dy: number, r: number, dx: number, bob: number, period: number, phase: number?)
	LevelKit.obstacle(k, offset, dy, {
		kind = "saw",
		hx = r,
		spin = 6,
		motion = { dx = dx, dy = bob, period = period, phase = phase },
	})
end

-- A crumbling ramp with a jump off its end.
local function brokenRamp(k: Kit, len: number, rise: number, gap: number, drop: number)
	LevelKit.crumbleBridge(k, len, rise)
	LevelKit.pit(k, gap, 40, -drop)
end

-- A road that falls down behind you, up to a lip.
local function crumbleLip(k: Kit)
	LevelKit.crumbleTrack(k, 48, 40, function(t)
		return 12 * t * t
	end)
end

-- One more jump on normal speed, to finish a section off.
local function lastJump(k: Kit)
	LevelKit.kicker(k, 45, 15)
	LevelKit.pit(k, 72, 40, -10)
	LevelKit.landing(k, 65, 32)
	LevelKit.flat(k, 50)
end

local function camera(k: Kit, x0: number, x1: number, distance: number, lower: number?)
	table.insert(k.cameraZones, { x0 = x0, x1 = x1, distance = distance, lower = lower })
end

-- Spikes on a timer in the dip behind a hill: let go uphill to wait.
local function light(k: Kit, period: number, phase: number)
	LevelKit.hill(k, 60, 14)
	LevelKit.hill(k, 55, -15)
	LevelKit.obstacle(k, 28, -2.2, {
		kind = "box",
		hx = 6,
		hy = 2.5,
		motion = { dx = 0, dy = 3.5, period = period, phase = phase },
	})
	LevelKit.flat(k, 70)
end

-- A loop with a saw going round inside it: go in just behind the saw.
local function sawLoop(k: Kit, r: number, spin: number, phase: number)
	table.insert(k.obstacles, {
		kind = "saw" :: "saw",
		x = k.x + r + 10,
		y = k.y + r,
		hx = 3,
		hy = 3,
		spin = 6,
		orbit = { r = r - 4, spin = spin, phase = phase },
	})
	LevelKit.loop(k, r)
end

return {
	-- Tier 5: levels 21-30.
	{
		name = "broken bridge", -- 21
		tier = 5,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 50)
			brokenRamp(k, 56, 8, 46, 14)
			brokenRamp(k, 56, 8, 50, 16)
			brokenRamp(k, 64, 10, 56, 18)
			LevelKit.crumbleBridge(k, 88, -18)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "freefall", -- 22
		tier = 5,
		drops = true,
		build = function(k)
			local x0 = k.x
			LevelKit.kicker(k, 45, 17)
			LevelKit.gap(k, 90, -70)
			LevelKit.landing(k, 150, 85)
			camera(k, x0, k.x - 60, 120, 24)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "crumble landing", -- 22
		tier = 5,
		drops = true,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 30)
			LevelKit.kicker(k, 45, 15)
			LevelKit.pit(k, 80, 90, -45)
			LevelKit.crumbleBridge(k, 130, -50)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "sweeping saws", -- 24
		tier = 5,
		settled = true,
		build = function(k)
			LevelKit.flat(k, 50)
			LevelKit.giver(k, -10)
			saw(k, 45, 3, 4.5, 12, 0, 2)
			saw(k, 75, 3, 4.5, -12, 0, 2)
			LevelKit.flat(k, 220)
			lastJump(k)
		end,
	},
	{
		name = "giant saw", -- 24
		tier = 5,
		settled = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.giver(k, -20)
			LevelKit.kicker(k, 45, 14)
			LevelKit.obstacle(k, 36, 6, { kind = "saw", hx = 11, spin = 6 })
			LevelKit.pit(k, 75, 40, -12)
			LevelKit.landing(k, 80, 38)
			-- Then a turning bar, with the phase gone.
			LevelKit.flat(k, 170)
			LevelKit.spinBar(k, 0, 9, 17, 1.2)
			LevelKit.flat(k, 110)
		end,
	},
	{
		name = "warp to crumble", -- 26
		tier = 5,
		drops = true,
		settled = true,
		build = function(k)
			LevelKit.hill(k, 100, 40)
			LevelKit.flat(k, 200)
			LevelKit.giver(k, -40)
			LevelKit.boost(k, -28)
			LevelKit.kicker(k, 45, 14)
			LevelKit.pit(k, 135, 50, -26)
			LevelKit.crumbleBridge(k, 140, -40)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "spike beats", -- 27
		tier = 5,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 110)
			LevelKit.popper(k, 0, 2, 2.4)
			LevelKit.popper(k, 130, 2, 2.4, 0.5)
			LevelKit.flat(k, 240)
		end,
	},
	{
		name = "five triangles", -- 29
		tier = 5,
		drops = true,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 190)
			LevelKit.triangleJumps(k, 5)
			LevelKit.flat(k, 80)
		end,
	},
	{
		name = "double switchback", -- 30
		tier = 5,
		fussy = true,
		still = true,
		build = function(k)
			LevelKit.flat(k, 70)
			LevelKit.switchback(k, 2)
			LevelKit.kicker(k, 45, 14)
			LevelKit.pit(k, 70, 40, -12)
			LevelKit.landing(k, 80, 42)
			LevelKit.flat(k, 50)
		end,
	},
	{
		name = "lift to crumble", -- 30
		tier = 5,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.updraft(k, 115, 18)
			LevelKit.crumbleBridge(k, 96, 14)
			LevelKit.pit(k, 50, 40, -14)
			LevelKit.crumbleBridge(k, 80, -20)
			LevelKit.flat(k, 60)
		end,
	},
	-- Tier 6: the hardest daily levels.
	{
		name = "tower wall", -- The Tower
		tier = 6,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 90)
			local x0 = k.x
			LevelKit.sawWall(k, 150, {
				{ up = 38, period = 3, phase = 0.3 },
				{ up = 84, period = 2.6, phase = 0.5 },
				{ up = 128, period = 2.8, phase = 0 },
			})
			LevelKit.flat(k, 30)
			LevelKit.paperclip(k)
			camera(k, x0 - 40, k.x, 135, 6)
			LevelKit.flat(k, 50)
			lastJump(k)
		end,
	},
	{
		name = "green lights", -- Green Light
		tier = 6,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 40)
			light(k, 2.4, 0)
			light(k, 2.4, 0.37)
			light(k, 2.2, 0.74)
			light(k, 2.2, 0.2)
			LevelKit.flat(k, 40)
			lastJump(k)
		end,
	},
	{
		name = "heavy light", -- Heavy Light
		tier = 6,
		drops = true,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.kicker(k, 50, 18)
			LevelKit.zone(k, 6, 100, -40, 80, 0.3)
			LevelKit.zone(k, 106, 70, -70, 80, 2.4)
			LevelKit.obstacle(k, 80, -8, { kind = "saw", hx = 12, spin = 3 })
			LevelKit.pit(k, 118, 60, -32)
			LevelKit.landing(k, 90, 40)
			LevelKit.flat(k, 70)
		end,
	},
	{
		name = "heavy air", -- Heavy Light
		tier = 6,
		drops = true,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 40)
			LevelKit.kicker(k, 60, 22)
			LevelKit.zone(k, 4, 90, -60, 70, 2.4)
			LevelKit.gap(k, 20, -20)
			LevelKit.landing(k, 90, 40)
			LevelKit.flat(k, 60)
			LevelKit.kicker(k, 32, 11)
			LevelKit.spikes(k, 10, 2)
			LevelKit.zone(k, 24, 60, -10, 60, 2.4)
			LevelKit.flat(k, 140, -4)
		end,
	},
	{
		name = "falling road", -- Domino
		tier = 6,
		drops = true,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 50)
			LevelKit.crumbleTrack(k, 180, 60, function(t)
				return -14 * t + (7 + 10 * t) * (1 - math.cos(3 * TAU * t)) / 2
			end)
			crumbleLip(k)
			LevelKit.pit(k, 40, 40, -12)
			LevelKit.crumbleTrack(k, 84, 60, function(t)
				return -24 * (1 - (1 - t) ^ 2)
			end)
			-- Sawtooth: short climbs and shorter drops.
			LevelKit.crumbleTrack(k, 126, 40, function(t)
				local u = t * 3 % 1
				return if t >= 1 then 0 elseif u < 0.6 then 9 * u / 0.6 else 9 * (1 - u) / 0.4
			end)
			crumbleLip(k)
			LevelKit.pit(k, 50, 40, -16)
			LevelKit.crumbleBridge(k, 80, -20)
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "narrow gap", -- Domino
		tier = 6,
		drops = true,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 110)
			crumbleLip(k)
			LevelKit.slot(k, 30, 4, 9)
			LevelKit.pit(k, 56, 60, -17)
			LevelKit.crumbleTrack(k, 110, 60, function(t)
				return -28 * (1 - (1 - t) ^ 2)
			end)
			LevelKit.flat(k, 90)
		end,
	},
	{
		name = "saw loops", -- Saw Loops
		tier = 6,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 100)
			sawLoop(k, 13, 3.4, 2)
			LevelKit.flat(k, 40)
			LevelKit.kicker(k, 40, 11)
			LevelKit.pit(k, 55, 40, -10)
			LevelKit.landing(k, 60, 28)
			LevelKit.flat(k, 100)
			sawLoop(k, 14, 3, 4)
			LevelKit.flat(k, 100)
		end,
	},
	{
		name = "carousel", -- Level 28, the hardest of its kind
		tier = 6,
		fussy = true,
		build = function(k)
			LevelKit.flat(k, 60)
			LevelKit.discRun(k, 4, { bob = 4, sway = 4 })
			LevelKit.flat(k, 60)
		end,
	},
	{
		name = "spiked run", -- harder than Overdrive
		tier = 6,
		drops = true,
		fussy = true,
		settled = true,
		build = function(k)
			LevelKit.flat(k, 90)
			LevelKit.giver(k, -25)
			LevelKit.triangleJumps(k, 5, { spiked = { 2, 4 } })
			LevelKit.flat(k, 140)
		end,
	},
} :: { Chunk }
