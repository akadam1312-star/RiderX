--!strict
-- Whole obstacles made of gadgets (shared/Gadgets), for infinite mode and for levels.

local LevelKit = require("./LevelKit")

type Kit = LevelKit.Kit

local GadgetPieces = {}

-- The view from further away, from `x0` to `x1`.
local function view(k: Kit, x0: number, x1: number, distance: number, lower: number?)
	table.insert(k.cameraZones, { x0 = x0, x1 = x1, distance = distance, lower = lower })
end

-- The road ends in a cannon. `far` is where the next road starts and `up` how much higher.
function GadgetPieces.cannonShot(k: Kit, far: number, up: number, period: number, power: number?)
	view(k, k.x - 60, k.x + far + 40, 130)
	LevelKit.cannon(k, 5, 2, 8, 56, period, power or 120)
	LevelKit.pit(k, far, 60, up)
	LevelKit.flat(k, 110)
end

-- Out of one cannon into the next. The second hangs about as high as the first can shoot
-- that far out, so aiming a little high or low still gets you in.
function GadgetPieces.cannonRelay(k: Kit, period: number)
	view(k, k.x - 60, k.x + 330, 140)
	LevelKit.cannon(k, 5, 2, 25, 56, period, 115)
	LevelKit.cannon(k, 125, 36, 8, 56, period, 120, 0.35)
	LevelKit.pit(k, 240, 60, 0)
	LevelKit.flat(k, 110)
end

-- Off a ramp onto `count` ropes in a row and down again.
function GadgetPieces.ropes(k: Kit, count: number)
	local step = 74
	view(k, k.x - 60, k.x + count * step + 90, 125, 6)
	LevelKit.kicker(k, 40, 12)
	for i = 0, count - 1 do
		LevelKit.rope(k, 42 + i * step, 34, 34)
	end
	LevelKit.pit(k, 95 + (count - 1) * step, 60, -16)
	LevelKit.landing(k, 90, 34)
end

-- Off an edge onto a row of trampolines.
function GadgetPieces.trampolines(k: Kit, count: number)
	local forward, power, step = 62, 56, 86
	view(k, k.x - 40, k.x + count * step + 80, 120, 4)
	for i = 0, count - 1 do
		LevelKit.bouncer(k, 14 + i * step, -16, 44, power, forward)
	end
	LevelKit.pit(k, count * step + 2, 60, -20)
	LevelKit.landing(k, 90, 22)
end

-- Trampolines that throw you unevenly: low, high, low. Every jump has room for another
-- number of flips.
function GadgetPieces.unevenTrampolines(k: Kit, powers: { number })
	local x0 = k.x
	local at = 14
	for i, power in powers do
		LevelKit.bouncer(k, at, -16, 44, power, 62)
		-- To the same spot on the next one, or to the road.
		at += 62 * 2 * power / 80
		if i == #powers then
			LevelKit.pit(k, at - 14, 60, -20)
		end
	end
	LevelKit.landing(k, 90, 22)
	view(k, x0 - 40, k.x - 40, 125, 4)
end

-- A boost strip and a jump you'd never make without it.
function GadgetPieces.boostJump(k: Kit, gap: number)
	local x0 = k.x
	LevelKit.booster(k, 40, 170)
	LevelKit.flat(k, 12)
	LevelKit.kicker(k, 55, 14)
	LevelKit.pit(k, gap, 110, -36)
	LevelKit.landing(k, 190, 84)
	view(k, x0, k.x - 60, 140, 20)
end

-- A boost strip into a loop three times the usual size.
function GadgetPieces.boostLoop(k: Kit, r: number)
	view(k, k.x - 40, k.x + 160, 130)
	LevelKit.booster(k, 40, 165)
	LevelKit.flat(k, r + 6)
	LevelKit.loop(k, r)
end

-- Shoot yourself out of a cannon into a ring, and out of the next one over the spikes.
function GadgetPieces.cannonRing(k: Kit, r: number, period: number)
	view(k, k.x - 60, k.x + 360, 140)
	LevelKit.cannon(k, 5, 2, 20, 56, period, 115)
	LevelKit.portal(k, 118, 34, r, 160, 20, 25, 85)
	LevelKit.pit(k, 262, 60, -30)
	LevelKit.landing(k, 90, 30)
end

-- Off a rope into a ring.
function GadgetPieces.ropeRing(k: Kit, r: number)
	view(k, k.x - 60, k.x + 340, 135)
	LevelKit.kicker(k, 40, 12)
	LevelKit.rope(k, 42, 34, 34)
	LevelKit.portal(k, 108, 20, r, 150, 20, 25, 85)
	LevelKit.pit(k, 250, 60, -30)
	LevelKit.landing(k, 90, 30)
end

-- A cannon that has to shoot you through a hole between two spiked blocks.
function GadgetPieces.cannonGap(k: Kit, opening: number, period: number)
	view(k, k.x - 60, k.x + 230, 130)
	LevelKit.cannon(k, 5, 2, 20, 48, period, 120)
	LevelKit.slot(k, 80, 44, opening)
	LevelKit.pit(k, 125, 60, 0)
	LevelKit.flat(k, 150)
end

-- The road runs into a ring and you come out of another one high above it, flying.
function GadgetPieces.portalLaunch(k: Kit, up: number)
	view(k, k.x - 80, k.x + 320, 135, 4)
	LevelKit.portal(k, 0, 5, 7, 90, up, 35, 85)
	LevelKit.flat(k, 6)
	LevelKit.pit(k, 180, 60, 0)
	LevelKit.landing(k, 130, 40)
end

-- Down a cliff into a ring at the bottom; the speed of the fall throws you out of the other.
function GadgetPieces.portalFall(k: Kit)
	view(k, k.x - 80, k.x + 300, 140, 16)
	LevelKit.hill(k, 90, -46)
	LevelKit.portal(k, 0, 5, 7, 60, 60, 25, 100)
	LevelKit.flat(k, 6)
	LevelKit.pit(k, 190, 60, 24)
	LevelKit.landing(k, 130, 36)
end

-- A ring hanging over spikes: jump into it, and the next one throws you on into a third.
function GadgetPieces.portalHop(k: Kit)
	view(k, k.x - 60, k.x + 330, 130)
	LevelKit.kicker(k, 40, 11)
	LevelKit.portal(k, 44, 7, 13, 90, 40, 8, 70)
	LevelKit.portal(k, 145, 30, 14, 170, 0, 40, 90)
	LevelKit.pit(k, 230, 60, -14)
	LevelKit.landing(k, 90, 34)
end

-- A giant saw sets off after you: keep going. `hard` puts more in the way.
function GadgetPieces.chase(k: Kit, speed: number, hard: boolean?)
	local x0 = k.x
	-- It has to know how far to come, so its end is filled in once the road is there.
	LevelKit.chaser(k, 0, 20, 52, speed)
	local saw = k.gadgets[#k.gadgets]
	LevelKit.flat(k, 60)
	LevelKit.waves(k, 120, 2, 7)
	LevelKit.flat(k, 20)
	LevelKit.kicker(k, 40, 11)
	LevelKit.pit(k, 52, 40, -4)
	LevelKit.landing(k, 50, 15)
	LevelKit.flat(k, if hard then 90 else 50)
	if hard then
		LevelKit.kicker(k, 32, 11)
		LevelKit.spikes(k, 12, 2)
		LevelKit.flat(k, 200, -8)
		LevelKit.kicker(k, 34, 6)
		LevelKit.pit(k, 50, 40, -14)
		LevelKit.landing(k, 60, 20)
	end
	LevelKit.flat(k, 40)
	if saw.kind == "chaser" then
		saw.x1 = k.x - 20
	end
	LevelKit.flat(k, 80)
	view(k, x0 - 60, k.x - 60, 140)
end

-- A cannon with saws going up and down in the way: fire when it's clear. The saws keep
-- time with the barrel, so every swing has the same good moments and you can learn them.
function GadgetPieces.cannonSaws(k: Kit, count: number, period: number)
	view(k, k.x - 60, k.x + 230, 130)
	local r = if count > 2 then 6 else 7
	LevelKit.cannon(k, 5, 2, 22, 52, period, 120)
	for i = 1, count do
		LevelKit.obstacle(k, 38 + i * 30, 22, {
			kind = "saw",
			hx = r,
			spin = 6,
			motion = { dx = 0, dy = 16, period = period, phase = 0.27 + 0.08 * i },
		})
	end
	LevelKit.pit(k, 135, 60, 0)
	LevelKit.flat(k, 150)
end

-- Two ropes with a saw between them: let go late and high, or low and early.
function GadgetPieces.ropeSaw(k: Kit, r: number)
	local x, y = k.x, k.y
	GadgetPieces.ropes(k, 2)
	table.insert(k.obstacles, { kind = "saw" :: "saw", x = x + 40 + 80, y = y + 50, hx = r, hy = r, spin = 6 })
end

-- Blown up through a hole in the spikes. The slower you go in, the higher you come out:
-- `height` 43 with an opening of 14 wants a slow run-up, 33.5 full speed.
function GadgetPieces.geyser(k: Kit, height: number, opening: number)
	LevelKit.kicker(k, 30, 4)
	LevelKit.zone(k, 10, 75, -40, 32, -0.45)
	LevelKit.slot(k, 92, height, opening)
	LevelKit.pit(k, 110, 40, 24)
	LevelKit.flat(k, 110)
end

-- The road splits twice, a saw on one way each time.
function GadgetPieces.crossroads(k: Kit, first: "high" | "low", second: "high" | "low")
	LevelKit.split(k, first)
	LevelKit.flat(k, 90)
	LevelKit.split(k, second)
end

return GadgetPieces
