--!strict
-- Daily level "Domino": the road falls down behind you from start to finish, and
-- it's rough: swells that throw you, a steep face, a sawtooth. One jump goes through a
-- narrow gap between spikes, with no phase to save you, and the two saws at the end want one.

local LevelKit = require("../../LevelKit")
local Types = require("../../Types")

local TAU = 2 * math.pi

local function build(pick: (number, number, number) -> number): Types.LevelDef
	local k = LevelKit.new(-40, 0)
	LevelKit.flat(k, 130)
	LevelKit.hint(k, -110, "DOMINO: the road falls behind you. Don't stop")
	local small, grow = pick(5, 3, 7), pick(8, 5, 9)
	-- Swells, each taller than the last, running downhill.
	LevelKit.crumbleTrack(k, 180, 60, function(t)
		return -14 * t + (small + grow * t) * (1 - math.cos(3 * TAU * t)) / 2
	end)
	-- Up to a lip, over a pit, onto a steep face.
	LevelKit.crumbleTrack(k, 48, 40, function(t)
		return 12 * t * t
	end)
	LevelKit.pit(k, 40, 40, -12)
	LevelKit.crumbleTrack(k, 84, 60, function(t)
		return -24 * (1 - (1 - t) ^ 2)
	end)
	-- A saw to phase through, so there's no phase left for the narrow gap.
	LevelKit.crumbleTrack(k, 72, 40, function()
		return 0
	end)
	LevelKit.obstacle(k, -36, 3, { kind = "saw", hx = 5, spin = 6 })
	local tooth = pick(8, 5, 9)
	-- Sawtooth: short climbs and shorter drops.
	LevelKit.crumbleTrack(k, 126, 40, function(t)
		local u = t * 3 % 1
		return if t >= 1 then 0 elseif u < 0.6 then tooth * u / 0.6 else tooth * (1 - u) / 0.4
	end)
	LevelKit.crumbleTrack(k, 100, 40, function()
		return 0
	end)
	-- The narrow gap: too fast and you fly into the top.
	LevelKit.hint(k, -170, "NARROW GAP: slow down, or you'll fly into the top")
	LevelKit.crumbleTrack(k, 48, 40, function(t)
		return 12 * t * t
	end)
	LevelKit.slot(k, 30, pick(4, 3, 6), 11)
	LevelKit.pit(k, 56, 60, -17)
	LevelKit.crumbleTrack(k, 110, 60, function(t)
		return -28 * (1 - (1 - t) ^ 2)
	end)
	-- Two saws on falling road, and one block to get through them.
	LevelKit.flat(k, 110)
	LevelKit.giver(k, -36)
	for i = 0, 1 do
		LevelKit.obstacle(k, 22 + i * 30, 3, {
			kind = "saw",
			hx = 4,
			spin = 6,
			motion = { dx = 0, dy = 3, period = 1.4, phase = i * 0.5 },
		})
	end
	LevelKit.crumbleBridge(k, 96, 0)
	LevelKit.flat(k, 200)

	return LevelKit.build(k, "daily", "Domino", -80)
end

return {
	key = "domino",
	name = "Domino",
	tip = "The road falls down behind you",
	build = build,
}
