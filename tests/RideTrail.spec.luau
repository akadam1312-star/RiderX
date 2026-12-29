--!strict
-- The threads of light rides leave behind: every legendary has its own, and none is bigger
-- than the plain one other rides leave.

local RideTrail = require("../src/shared/RideTrail")
local Vehicles = require("../src/shared/Vehicles")

print("RideTrail")

local plain = RideTrail.styleOf("motorbike")
assert(#plain.strands == 3 and not plain.mote, "an ordinary ride leaves three plain threads")

local used: { [any]: string } = {}
for _, v in Vehicles.LIST do
	local style = RideTrail.styleOf(v.id)
	if v.rarity == "Legendary" then
		assert(style ~= plain, `{v.id} has a trail of its own`)
		assert(not used[style], `{v.id} has the same trail as {used[style]}`)
		used[style] = v.id
	elseif v.rarity ~= "Mythic" then
		assert(style == plain, `{v.id} leaves a plain one`)
	end
end
for id in RideTrail.STYLES do
	assert(Vehicles.get(id), `no ride called {id}`)
end
for _, r in Vehicles.RECOLORS do
	assert(RideTrail.styleOf(r.id) == RideTrail.styleOf(Vehicles.baseId(r.id)), `{r.id}: a recolor weaves what its ride weaves`)
end
print("  ok  every legendary has its own, recolors too")

-- These are meant to have corners.
local SHARP: { [string]: boolean } = { bolt = true, step = true, flame = true, dune = true, rope = true, saw = true, shard = true, stairs = true }

local function height(s: RideTrail.State, i: number): number
	return s.highs[i] - s.lows[i]
end

used[RideTrail.styleOf("dreadwake")] = "mythics"
for style, name in used do
	local simple = 0
	for i, t in style.strands do
		assert(t.life <= RideTrail.LONGEST, `{name}: thread {i} lasts too long`)
		assert(t.clear >= 0 and t.clear < 1 and t.white >= 0 and t.white <= 1, `{name}: thread {i} can be drawn`)
		simple += if t.detail then 0 else 1
	end
	assert(#style.strands <= 8 and simple >= 2 and simple <= 6, `{name}: {#style.strands} threads, {simple} with low graphics`)
	for _, fps in { 24, 60, 144 } do
		local s = RideTrail.new(style, -0.5)
		local count = #s.strokes
		assert(count <= 24, `{name}: {count} strokes`)
		local x, seen = 0, 0
		local was: { number } = {}
		for f = 1, 3 * fps do
			local t = f / fps
			local lit = t < 2
			x += 110 / fps
			local y = 6 * math.sin(2 * t)
			RideTrail.step(s, x, y, 5 * t, lit, 1 / fps)
			for i, strand in style.strands do
				assert(s.lows[i] >= RideTrail.LOW - 1e-6 and s.highs[i] <= RideTrail.HIGH + 1e-6, `{name}: thread {i} from {s.lows[i]} to {s.highs[i]}`)
				assert(height(s, i) > 0, `{name}: thread {i} has a width`)
				local mid = (s.lows[i] + s.highs[i]) / 2
				if was[i] then
					local most = if SHARP[strand.weave] then 2 else 1.3
					assert(math.abs(mid - was[i]) <= most * strand.swing + 0.001, `{name}: thread {i} jumps at {fps} frames a second`)
				end
				was[i] = mid
			end
			for i, o in s.strokes do
				for _, v in { o.x, o.y, o.z, o.angle, o.len, o.width, o.alpha } do
					assert(v == v and math.abs(v) < 1e5, `{name}: broken number in speck {i}`)
				end
				assert(o.alpha >= 0 and o.alpha <= 1 and o.len > 0 and o.width > 0, `{name}: speck {i} can be drawn`)
				if o.alpha > 0 then
					seen += 1
					assert(o.len < 0.6, `{name}: specks are small`)
					assert(math.abs(o.y - y) < 6 and x - o.x < 45 and x - o.x > -4, `{name}: speck {i} at {o.x - x} {o.y - y}`)
				end
			end
		end
		assert(not s.shown, `{name}: the specks are gone a moment later`)
		assert(seen > 0 or not style.mote, `{name}: specks to see`)
		RideTrail.step(s, x, 0, 0, true, 1 / fps)
		RideTrail.step(s, x + 500, 0, 0, true, 1 / fps)
		RideTrail.reset(s)
		for _, o in s.strokes do
			assert(o.alpha == 0, `{name}: nothing left after a reset`)
		end
	end
end
print("  ok  no bigger and no longer than a plain one, whatever the frame rate")
