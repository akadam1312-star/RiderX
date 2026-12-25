--!strict
-- The legendaries' small phase effects: every legendary has its own, they stay small, never
-- break or jump, and are gone when they should be.

local FireColors = require("../src/shared/FireColors")
local LegendPhase = require("../src/shared/LegendPhase")
local Vehicles = require("../src/shared/Vehicles")

print("LegendPhase")

local DT = 1 / 60
local users: { [string]: string } = {}
local styles: { LegendPhase.Style } = {}
for _, v in Vehicles.LIST do
	local style = LegendPhase.styleOf(v.id)
	assert((style ~= nil) == (v.rarity == "Legendary"), `{v.id}: legendaries, and only legendaries, have one`)
	if style then
		assert(not users[style], `{v.id} has the same effect as {users[style]}`)
		users[style] = v.id
		table.insert(styles, style)
	end
end
for id in LegendPhase.STYLES do
	assert(Vehicles.get(id), `no ride called {id}`)
end
for _, r in Vehicles.RECOLORS do
	assert(LegendPhase.styleOf(r.id) == LegendPhase.styleOf(Vehicles.baseId(r.id)), `{r.id}: a recolor does what its ride does`)
	assert(not LegendPhase.styleOf(r.id) or FireColors.BY_RIDE[r.id], `{r.id} has colours for it`)
end
print(`  ok  {#styles} legendaries, each with its own, recolors too`)

-- Bolts of lightning jump about and things that stream past start over: what may move a lot
-- between two frames has to be (nearly) unseen when it does.
local PATHS: { [string]: (number) -> (number, number, number) } = {
	flat = function(t)
		return 115 * t, 0, 0
	end,
	flip = function(t)
		return 90 * t, 40 * t - 30 * t * t, 7 * t
	end,
	loop = function(t)
		return 14 * math.sin(6 * t), -14 * math.cos(6 * t), 6 * t
	end,
	back = function(t)
		return 40 * math.sin(3 * t), 0, 0
	end,
}
local FROM, TO = 0.2, 1.8
for _, style in styles do
	for name, path in PATHS do
		local s = LegendPhase.new(style, 1.6)
		local count = #s.strokes
		assert(count > 0 and count <= 110, `{style}: {count} strokes`)
		local most, plain = 0, 0
		local was: { { number } } = {}
		for f = 1, math.floor(2.6 / DT) do
			local t = f * DT
			local x, y, angle = path(t)
			LegendPhase.step(s, x, y, angle, t >= FROM and t < TO, DT)
			assert(#s.strokes == count, `{style} {name}: the number of strokes never changes`)
			if t < FROM or t > TO + 0.5 then
				assert(not s.shown, `{style} {name}: nothing to see at {t}`)
			end
			if not s.shown then
				continue
			end
			local seen, simple = 0, 0
			for i, o in s.strokes do
				for _, v in { o.x, o.y, o.z, o.angle, o.len, o.width, o.alpha } do
					assert(v == v and math.abs(v) < 1e4, `{style} {name}: broken number in stroke {i}`)
				end
				assert(o.alpha >= 0 and o.alpha <= 1 and o.len > 0 and o.width > 0, `{style} {name}: stroke {i}`)
				local dx, dy = o.x - x, o.y - y
				local far = math.sqrt(dx * dx + dy * dy) + (if o.round then 0 else o.len / 2)
				if o.alpha > 0 then
					seen += 1
					simple += if o.detail then 0 else 1
					assert(far <= LegendPhase.REACH, `{style} {name}: stroke {i} is {far} studs out`)
				end
				local old = was[i]
				if old and name == "flat" and old[3] > 0.35 and o.alpha > 0.35 then
					local jump = math.sqrt((dx - old[1]) ^ 2 + (dy - old[2]) ^ 2)
					assert(jump < 0.7, `{style}: stroke {i} jumps {jump} studs at {t}`)
				end
				was[i] = { dx, dy, o.alpha }
			end
			most, plain = math.max(most, seen), math.max(plain, simple)
		end
		assert(most > 8 and plain > 5, `{style} {name}: something to see, with low graphics too`)
	end
end
print("  ok  they stay close to the car, move smoothly and go away")
