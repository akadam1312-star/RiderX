--!strict
-- First prototype level. Original layout: kickers, a big gap, and two spike
-- floors that need phase. Units are studs; x runs to the right, y is up.

local Types = require("../Types")

local function pts(list: { { number } }): { Types.Vec2 }
	local out: { Types.Vec2 } = {}
	for _, p in list do
		table.insert(out, { x = p[1], y = p[2] })
	end
	return out
end

local function spikeRow(firstX: number, count: number, baseY: number): { Types.SpikeDef }
	local out: { Types.SpikeDef } = {}
	for i = 0, count - 1 do
		table.insert(out, { x = firstX + i * 6, y = baseY, w = 6, h = 4 })
	end
	return out
end

local spikes: { Types.SpikeDef } = {}
for _, row in { spikeRow(290, 3, 0), spikeRow(680, 6, -20), spikeRow(1270, 3, -60) } do
	for _, sp in row do
		table.insert(spikes, sp)
	end
end

local level: Types.LevelDef = {
	id = "level1",
	name = "Neon Run",
	startX = 0,
	pieces = {
		-- Runway into the first kicker.
		pts({ { -40, 0 }, { 60, 0 }, { 78, 5 }, { 95, 13 } }),
		-- Landing slope, first spike floor, then the long hill.
		pts({
			{ 150, 8 },
			{ 175, 2 },
			{ 200, 0 },
			{ 360, 0 },
			{ 400, 14 },
			{ 430, 30 },
			{ 440, 35 },
		}),
		-- Big drop, second spike floor, small kicker.
		pts({
			{ 520, 12 },
			{ 560, -8 },
			{ 600, -20 },
			{ 760, -20 },
			{ 780, -16 },
			{ 795, -8 },
		}),
		-- Long landing slope and valley into the big launch.
		pts({
			{ 845, -14 },
			{ 900, -30 },
			{ 960, -42 },
			{ 1040, -42 },
			{ 1075, -30 },
			{ 1095, -18 },
		}),
		-- Final landing, last spikes, finish.
		pts({ { 1145, -26 }, { 1190, -45 }, { 1230, -60 }, { 1360, -60 } }),
	},
	spikes = spikes,
	givers = {
		{ x = 240, y = 1.5 },
		{ x = 645, y = -18.5 },
		{ x = 1240, y = -58.5 },
	},
	finishX = 1330,
	killY = -120,
}

return level
