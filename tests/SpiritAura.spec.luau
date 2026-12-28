--!strict
-- What drifts off a phase spirit: a fixed number of strokes, nothing before the first phase,
-- motes that are left behind and all gone soon after, and the right colours for the paint.

local PhaseSpirit = require("../src/shared/PhaseSpirit")
local SpiritAura = require("../src/shared/SpiritAura")

print("SpiritAura")

local DT = 1 / 60

local function lit(a: SpiritAura.State): number
	local n = 0
	for _, o in a.strokes do
		if o.alpha > 0 then
			n += 1
		end
	end
	return n
end

for _, kind in { "shark", "dragon", "krampus", "reindeer", "phoenix", "kraken" } :: { PhaseSpirit.Kind } do
	local s, a = PhaseSpirit.new(kind), SpiritAura.new(PhaseSpirit.painted(kind))
	local count = #a.strokes
	-- Some are painted in full, so there is more of them; much of them is stiff, and
	-- client/BikeView only resizes what changes shape.
	local most, mostLow = 560, 290
	if PhaseSpirit.painted(kind) then
		most, mostLow = 960, 430
	end
	assert(#s.strokes + count < most, `{kind}: {#s.strokes + count} strokes is too many for a phone`)
	local plain = 0
	for _, list in { s.strokes, a.strokes } do
		for _, o in list do
			if not o.detail then
				plain += 1
			end
		end
	end
	assert(plain < mostLow, `{kind}: {plain} strokes is too many for low graphics`)
	local x = 0
	local function run(seconds: number, phasing: boolean)
		for _ = 1, math.floor(seconds / DT + 0.5) do
			x += 100 * DT
			local y = 4 * math.sin(x / 30)
			PhaseSpirit.step(s, x, y, phasing, DT)
			SpiritAura.step(a, s, x, y, DT)
			assert(#a.strokes == count, `{kind}: the number of strokes never changes`)
			for i, o in a.strokes do
				if o.alpha > 0 then
					local sum = o.x + o.y + o.angle + o.len + o.width + o.alpha
					assert(sum == sum and math.abs(sum) < 1e6, `{kind}: stroke {i} broke`)
					assert(o.alpha <= 1 and o.width > 0 and o.len > 0, `{kind}: stroke {i} can be drawn`)
					assert(math.abs(o.x - x) < 90 and math.abs(o.y - y) < 40, `{kind}: stroke {i} stays in view`)
					assert(o.z < -2, `{kind}: stroke {i} is behind the track`)
				end
			end
		end
	end
	run(1, false)
	assert(lit(a) == 0 and not a.shown, `{kind}: nothing before a phase`)
	run(1.2, true)
	assert(lit(a) > 90, `{kind}: plenty in the air ({lit(a)})`)
	local behind = 0
	for _, m in a.motes do
		if m.life > 0 and m.x < x - 12 then
			behind += 1
		end
	end
	assert(behind >= 12, `{kind}: motes are left behind ({behind})`)
	run(PhaseSpirit.LEAVE + 0.1, false)
	assert(not s.shown and a.shown, `{kind}: motes outlive the body`)
	run(1.2, false)
	assert(lit(a) == 0 and not a.shown, `{kind}: then they're all gone`)
	run(0.8, true)
	SpiritAura.reset(a)
	assert(lit(a) == 0, `{kind}: reset clears the air`)
	run(0.5, true)
	SpiritAura.step(a, s, x + 400, 0, DT)
	assert(lit(a) == 0, `{kind}: a new run starts clean`)
end
print("  ok  drifts, stays behind and clears")

local function light(c: { number }): number
	return (c[1] + c[2] + c[3]) / 3
end
local red = { 1, 0.1, 0.24 }
local black = PhaseSpirit.palette({ 0.14, 0.13, 0.17 }, red)
local white = PhaseSpirit.palette({ 0.83, 0.85, 0.89 }, red)
local jade = PhaseSpirit.palette({ 0.05, 0.53, 0.35 }, { 1, 0.77, 0.24 })
assert(light(black.colors.fill) < 0.05 and light(black.colors.halo) < 0.08, "a black ride's spirit is black")
assert(light(black.colors.line) > 0.3, "with an edge you can see")
assert(light(white.colors.fill) > 0.9 and light(white.colors.halo) > 0.9, "a white one's is white")
assert(jade.colors.halo[2] > 1.4 * jade.colors.halo[1], "the rest keep their colour")
print("  ok  colours")
