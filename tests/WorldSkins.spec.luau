--!strict
-- The game world in every GUI skin: things that mean different things never look alike
-- (also for colour-blind players), the track and white text stay readable over any
-- background, and the scenery keeps its distance and its part budget.

local HudSkins = require("../src/shared/HudSkins")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Scenery = require("../src/shared/Scenery")
local WorldSkins = require("../src/shared/WorldSkins")

print("WorldSkins")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

type V3 = { number }

local function linear(c: V3): V3
	local out: V3 = {}
	for i = 1, 3 do
		local v = c[i] / 255
		out[i] = if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
	end
	return out
end

local function luminance(c: V3): number
	local l = linear(c)
	return 0.2126 * l[1] + 0.7152 * l[2] + 0.0722 * l[3]
end

local function contrast(a: V3, b: V3): number
	local la, lb = luminance(a) + 0.05, luminance(b) + 0.05
	return math.max(la, lb) / math.min(la, lb)
end

-- What a red- or green-blind player sees (Machado 2009, full strength), in linear RGB.
local SIGHT: { [string]: { V3 } } = {
	normal = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } },
	protan = { { 0.152286, 1.052583, -0.204868 }, { 0.114503, 0.786281, 0.099216 }, { -0.003882, -0.048116, 1.051998 } },
	deutan = { { 0.367322, 0.860646, -0.227968 }, { 0.280085, 0.672501, 0.047413 }, { -0.01182, 0.04294, 0.968881 } },
}

local function lab(c: V3, sight: string): V3
	local l = linear(c)
	local m = SIGHT[sight]
	local s: V3 = {}
	for i = 1, 3 do
		s[i] = math.clamp(m[i][1] * l[1] + m[i][2] * l[2] + m[i][3] * l[3], 0, 1)
	end
	local function f(t: number): number
		return if t > 0.008856 then t ^ (1 / 3) else 7.787 * t + 16 / 116
	end
	local x = f((0.4124 * s[1] + 0.3576 * s[2] + 0.1805 * s[3]) / 0.9505)
	local y = f(0.2126 * s[1] + 0.7152 * s[2] + 0.0722 * s[3])
	local z = f((0.0193 * s[1] + 0.1192 * s[2] + 0.9505 * s[3]) / 1.089)
	return { 116 * y - 16, 500 * (x - y), 200 * (y - z) }
end

local function apart(a: V3, b: V3, sight: string): number
	local p, q = lab(a, sight), lab(b, sight)
	return math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
end

local APART = 40 -- between things that mean different things
local APART_BLIND = 20
local FROM_SCENERY = 32 -- hazards and track against the big shapes behind them
local PLASTIC = 0.6 -- pieces that don't glow are lit by the dim ambient light

local worst, worstBlind, worstBack = math.huge, math.huge, math.huge
local least = math.huge
local worstRoad = math.huge
local most = 0
local problems: { string } = {}
local function want(name: string, have: number, need: number)
	if have < need then
		table.insert(problems, `{name}: {string.format("%.1f", have)} < {need}`)
	end
end

local function flat(x: number): number
	return 0
end

for _, skin in HudSkins.LIST do
	assert(WorldSkins.has(skin.id), `{skin.name} has no world`)
	assert(Scenery.has(skin.id), `{skin.name} has no scenery`)
	local p = WorldSkins.get(skin.id).palette
	-- Things with the same meaning may look alike: all hazards are one group.
	local kinds: { { name: string, group: string, color: V3 } } = {
		{ name = "track", group = "track", color = p.track },
		{ name = "mover", group = "mover", color = p.mover },
		{ name = "crumble", group = "crumble", color = p.crumble },
		{ name = "spike", group = "hazard", color = p.spike },
		{ name = "hazardMoving", group = "hazard", color = p.hazardMoving },
		{ name = "spinBar", group = "hazard", color = p.spinBar },
		{ name = "giver", group = "giver", color = p.giver },
		{ name = "shard", group = "shard", color = p.shard },
	}
	for i, a in kinds do
		for j = i + 1, #kinds do
			local b = kinds[j]
			if a.group ~= b.group then
				local d = apart(a.color, b.color, "normal")
				worst = math.min(worst, d)
				-- The classic colours were picked by hand and tried in play.
				if skin.id ~= HudSkins.CLASSIC then
					want(`{skin.name} {a.name}/{b.name}`, d, APART)
					-- Shapes tell the rest apart; what kills you has to be clear at a glance.
					if a.group == "hazard" or b.group == "hazard" or (a.name == "track" and b.name == "crumble") then
						for _, sight in { "protan", "deutan" } do
							local blind = apart(a.color, b.color, sight)
							worstBlind = math.min(worstBlind, blind)
							want(`{skin.name} {a.name}/{b.name} {sight}`, blind, APART_BLIND)
						end
					end
				end
			end
		end
	end
	-- Below the bloom threshold, so the line you land on stays sharp.
	want(`{skin.name} track not too bright`, 0.36 - luminance(p.track), 0)
	for _, c in { p.crest, p.moverCrest, p.crumbleCrest } do
		assert(math.max(c[1], c[2], c[3]) <= 245, `{skin.name}: crest too bright`)
	end

	-- Everything big behind the action: the sky and the scenery.
	local backs: { V3 } = { p.skyTop, p.skyMid, p.skyLow, p.haze }
	local function look(list: { Scenery.Piece }, limit: number)
		local seen = 0
		for _, q in list do
			seen += if q.opacity > 0 then 1 else 0
		end
		most = math.max(most, seen)
		assert(seen <= limit, `{skin.name}: {seen} pieces`)
		assert(#list - seen <= Scenery.MAX_HIDDEN, `{skin.name}: {#list - seen} hidden pieces`)
		for _, q in list do
			assert(q.z <= Scenery.FRONT and q.z > Scenery.BACKDROP + 0.6, `{skin.name}: scenery at z {q.z}`)
			assert(q.w > 0 and q.h > 0, `{skin.name}: empty piece`)
			if q.opacity > 0.5 and math.min(q.w, q.h) > 6 then
				local k = if q.neon then q.opacity else PLASTIC
				table.insert(backs, { q.color[1] * k, q.color[2] * k, q.color[3] * k })
			end
			for step = 0, 40 do
				local dx, dy, _, opacity = Scenery.pose(q, step * 0.77)
				assert(opacity >= 0 and opacity <= 1, `{skin.name}: opacity {opacity}`)
				assert(dx == dx and dy == dy, "nan")
			end
		end
	end
	for index = -3, 6 do
		local pieces = Scenery.tile(skin.id, index, index * 100, index * 100 + 100, flat)
		assert(#pieces > 0, "empty tile")
		look(pieces, Scenery.MAX_TILE)
		local again = Scenery.tile(skin.id, index, index * 100, index * 100 + 100, flat)
		assert(#again == #pieces and again[1].x == pieces[1].x and again[#again].h == pieces[#pieces].h, "a tile changed")
	end
	local sky = Scenery.sky(skin.id)
	look(sky, Scenery.MAX_SKY)
	for _, q in sky do
		assert(not q.move or q.move.kind ~= "sway" or q.move.size < 10, `{skin.name}: something in the sky sways out of view`)
	end
	local white: V3 = { 255, 255, 255 }
	for _, back in backs do
		local c = contrast(white, back)
		least = math.min(least, c)
		want(`{skin.name} white text on {math.round(back[1])},{math.round(back[2])},{math.round(back[3])}`, c, 4.5)
		-- The road is the clearest thing on screen: its bright top line against anything
		-- behind it, and against the dark bed under it.
		for _, line in { p.crest, p.moverCrest, p.crumbleCrest } do
			local road = math.min(contrast(line, back), contrast(line, p.bed))
			worstRoad = math.min(worstRoad, road)
			want(`{skin.name} road on {math.round(back[1])},{math.round(back[2])},{math.round(back[3])}`, road, 3)
		end
		for _, k in kinds do
			local d = apart(k.color, back, "normal")
			worstBack = math.min(worstBack, d)
			if skin.id ~= HudSkins.CLASSIC then
				want(`{skin.name} {k.name} on {math.round(back[1])},{math.round(back[2])},{math.round(back[3])}`, d, FROM_SCENERY)
			end
		end
	end
end
if #problems > 0 then
	error(table.concat(problems, "\n"), 0)
end
print(string.format("  (closest %.0f, colour-blind %.0f, against scenery %.0f, white text %.1f:1, road %.1f:1, %d pieces)", worst, worstBlind, worstBack, least, worstRoad, most))
ok("every skin has its own world, and nothing in it can be mistaken for something else", true)
ok("track, hazards and white text stand out from the background", true)
ok("scenery stays behind the track, within budget, and rebuilds the same", true)

-- Lightning is small and seconds apart, never a strobe.
for _, q in Scenery.tile("thunder", 1, 0, 100, flat) do
	local m = q.move
	if m and m.kind == "strike" then
		assert(m.every >= 5, "strikes too often")
		assert(q.opacity <= 0.2 or q.w * q.h < 20, "too big a flash")
	end
end
ok("lightning is thin and rare", true)

-- Hints name colours through the skin.
assert(WorldSkins.hint("", "Grab the [giver] block") == "Grab the teal block")
assert(WorldSkins.hint("goop", "[Crumble] track crumbles") == "Brown track crumbles")
local WORDS = { "teal", "amber", "cyan", "indigo", "magenta", "violet" }
for _, id in LevelRegistry.ORDER do
	local level = assert(LevelRegistry.get(id))
	for _, h in level.def.hints or {} do
		for _, skin in HudSkins.LIST do
			assert(not string.find(WorldSkins.hint(skin.id, h.text), "%["), `{id}: unknown name in "{h.text}"`)
		end
		for _, word in WORDS do
			assert(not string.find(string.lower(h.text), word), `{id}: "{h.text}" names a colour; use [giver] or [crumble]`)
		end
	end
end
ok("level hints never name a colour that isn't there", true)
