--!strict
-- The mythic rides' phase spirits: always the same strokes, no broken numbers, gone when they
-- should be, and smooth: nothing jumps from one frame to the next, even over kinks, in loops
-- and when phase is started again straight away.

local PhaseSpirit = require("../src/shared/PhaseSpirit")
local Vehicles = require("../src/shared/Vehicles")

print("PhaseSpirit")

local DT = 1 / 60
local KINDS: { PhaseSpirit.Kind } = { "shark", "dragon", "krampus", "reindeer", "phoenix", "kraken" }

local function drawn(s: PhaseSpirit.State): number
	local n = 0
	for _, st in s.strokes do
		if st.alpha > 0 then
			n += 1
		end
	end
	return n
end

for _, v in Vehicles.LIST do
	assert((v.spirit ~= nil) == (v.rarity == "Mythic"), `{v.id}: mythics, and only mythics, have a spirit`)
end
for _, r in Vehicles.RECOLORS do
	local base = Vehicles.get(Vehicles.baseId(r.id))
	assert(base and r.spirit == base.spirit, `{r.id}: a recolor turns into the same spirit as its ride`)
end
print("  ok  every mythic has one, recolors too")

-- Where stroke `i` is. A triangle is drawn as two halves that may be cut differently from one
-- frame to the next, so what counts is the middle of both.
local function middle(s: PhaseSpirit.State, i: number): (number, number)
	local st = s.strokes[i]
	if not st.tri then
		return st.x, st.y
	end
	local first = if st.tri > 0 then i else i - 1
	local sx, sy, whole = 0, 0, 0
	for j = first, first + 1 do
		local o = s.strokes[j]
		local area = o.len * o.width
		local lx, ly = (o.tri :: number) * o.len / 6, -o.width / 6
		local c, sn = math.cos(o.angle), math.sin(o.angle)
		sx, sy, whole = sx + (o.x + lx * c - ly * sn) * area, sy + (o.y + lx * sn + ly * c) * area, whole + area
	end
	return sx / whole, sy / whole
end

-- Rides `path(t)` for `seconds`, phasing between `from` and `to`, and checks every frame.
local function ride(kind: PhaseSpirit.Kind, name: string, seconds: number, from: number, to: number, path: (number) -> (number, number))
	local s = PhaseSpirit.new(kind)
	local count = #s.strokes
	local before: { { number } } = {}
	local lastX, lastY = path(0)
	for f = 1, math.floor(seconds / DT) do
		local t = f * DT
		local x, y = path(t)
		PhaseSpirit.step(s, x, y, t >= from and t < to, DT)
		assert(#s.strokes == count, `{kind} {name}: the number of strokes never changes`)
		if t < from or t > to + PhaseSpirit.LEAVE + 2 * DT then
			assert(not s.shown, `{kind} {name}: nothing to see at {t}`)
		end
		if t > from + PhaseSpirit.APPEAR and t < to then
			assert(s.shown and drawn(s) > count * 0.8, `{kind} {name}: all there while phasing`)
		end
		if s.shown then
			for i, st in s.strokes do
				local sum = st.x + st.y + st.z + st.angle + st.len + st.width + st.alpha
				assert(sum == sum and math.abs(sum) < 1e6, `{kind} {name}: stroke {i} broke at {t}`)
				assert(st.alpha >= 0 and st.alpha <= 1 and st.width > 0, `{kind} {name}: stroke {i} can be drawn`)
				if st.alpha > 0 then
					assert(math.abs(st.x - x) < 60 and math.abs(st.y - y) < 60, `{kind} {name}: stroke {i} stays with the ride`)
				end
				-- Movement next to the ride, not across the world.
				local mx, my = middle(s, i)
				local rx, ry = mx - x, my - y
				local old = before[i]
				if old and st.alpha > 0.2 and old[3] > 0.2 then
					local step = math.sqrt((rx - old[1]) ^ 2 + (ry - old[2]) ^ 2)
					local moved = math.sqrt((x - lastX) ^ 2 + (y - lastY) ^ 2)
					-- Krampus strikes on his way out, the reindeer charges and the phoenix throws its wings
					-- back, all meant to be fast.
					local most = if kind == "krampus" and s.leave > 0 then (if st.tint == "wood" then 9 else 6.5) elseif (kind == "reindeer" or kind == "phoenix") and s.leave > 0 then 4.6 else 2.2
					assert(step < most + moved, `{kind} {name}: stroke {i} ({st.tint}) jumped {step} of {moved} at {t}, from {old[1]} {old[2]} to {rx} {ry}, side {s.side}`)
					assert(math.abs(st.alpha - old[3]) < 0.35, `{kind} {name}: stroke {i} flickered at {t}`)
				end
				before[i] = { rx, ry, st.alpha }
			end
		else
			table.clear(before)
		end
		lastX, lastY = x, y
	end
end

for _, kind in KINDS do
	ride(kind, "flat", 3, 0.5, 1.9, function(t)
		return 110 * t, 1
	end)
	ride(kind, "kinks", 3, 0.5, 1.9, function(t)
		local x = 100 * t
		local k = x % 60
		return x, 1 + (if k < 30 then k else 60 - k) * 0.4
	end)
	ride(kind, "loop", 3, 0.6, 2, function(t)
		local a = t * 100 / 18
		return 18 * math.sin(a), 18 - 18 * math.cos(a)
	end)
	ride(kind, "backwards", 3, 0.5, 1.9, function(t)
		return -30 * t, 1
	end)
	ride(kind, "standing still", 3, 0.5, 1.9, function(_)
		return 5, 1
	end)
	ride(kind, "stopping dead", 3, 0.5, 1.9, function(t)
		return 90 * math.min(t, 1.1), 1
	end)
end
print("  ok  smooth on flat, kinked, looping and stopped rides")

-- The way it leaves: the others ahead and down, the dragon and the phoenix ahead and up.
for _, kind in KINDS do
	local s = PhaseSpirit.new(kind)
	local x = 0
	local function run(seconds: number, phasing: boolean): (number, number)
		for _ = 1, math.floor(seconds / DT + 0.5) do
			x += 100 * DT
			PhaseSpirit.step(s, x, 1, phasing, DT)
		end
		local sx, sy, n = 0, 0, 0
		for _, st in s.strokes do
			if st.alpha > 0 then
				sx, sy, n = sx + st.x - x, sy + st.y, n + 1
			end
		end
		return sx / math.max(n, 1), sy / math.max(n, 1)
	end
	run(0.5, false)
	local x0, y0 = run(1.4, true)
	local x1, y1 = run(PhaseSpirit.LEAVE * 0.6, false)
	assert(x1 > x0 + 1, `{kind}: leaves ahead of the ride`)
	assert(if kind == "dragon" or kind == "phoenix" then y1 > y0 else y1 < y0, `{kind}: leaves the right way up or down`)
	-- Phase again before it has gone: a fresh one, with nothing left over.
	run(DT, true)
	assert(s.shown and s.leave == 0 and s.appear < 0.2, `{kind}: starts afresh`)
	-- A respawn far away clears it.
	PhaseSpirit.step(s, x + 500, 1, false, DT)
	assert(not s.shown, `{kind}: a new run starts without it`)
	PhaseSpirit.step(s, x + 501, 1, true, DT)
	PhaseSpirit.reset(s)
	assert(not s.shown, `{kind}: reset puts it away`)
end
print("  ok  leaves, restarts and resets")

-- All but the dragon stay behind the track and the ride; only the dragon comes in front.
for _, kind in { "shark", "krampus", "reindeer", "phoenix", "kraken" } :: { PhaseSpirit.Kind } do
	local s = PhaseSpirit.new(kind)
	for f = 1, 60 do
		PhaseSpirit.step(s, f * 1.6, 1, true, DT)
	end
	for _, st in s.strokes do
		assert(st.alpha == 0 or st.z <= PhaseSpirit.BACK_Z + 0.5, `the {kind} is behind the track`)
	end
end
print("  ok  depth")
