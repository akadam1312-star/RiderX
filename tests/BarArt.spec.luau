--!strict
-- The phase bar in every GUI skin: it stays readable (you can always see how full it is),
-- keeps clear of the text around it, and never draws too much.

local BarArt = require("../src/shared/BarArt")
local HudSkins = require("../src/shared/HudSkins")

print("BarArt")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

local W, H = 384, 24

-- Brightness of the drawn picture at a point, 0..1.
local function brightnessAt(c: BarArt.Canvas, x: number, y: number): number
	local r, g, b = 0, 0, 0
	for i = 1, c.count do
		local s = c.shapes[i]
		local a = math.rad(-s.rot)
		local dx, dy = x - s.x, y - s.y
		local lx, ly = math.abs(dx * math.cos(a) - dy * math.sin(a)), math.abs(dx * math.sin(a) + dy * math.cos(a))
		local hw, hh = s.w / 2, s.h / 2
		if s.ring == 0 and lx <= hw and ly <= hh then
			local cx, cy = math.max(0, lx - (hw - s.round)), math.max(0, ly - (hh - s.round))
			if cx * cx + cy * cy <= s.round * s.round or s.round == 0 then
				-- Where along its fade this point is.
				local u = 0
				if s.grad > 0 then
					local ux, uy = dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a)
					u = if s.grad == 2 then uy / s.h + 0.5 else ux / s.w + 0.5
				end
				local alpha = s.alpha + (s.alpha2 - s.alpha) * u
				r += (s.r + (s.r2 - s.r) * u - r) * alpha
				g += (s.g + (s.g2 - s.g) * u - g) * alpha
				b += (s.b + (s.b2 - s.b) * u - b) * alpha
			end
		end
	end
	return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
end

-- Average over a patch in the lower middle of the bar, between two places along it.
local function patch(c: BarArt.Canvas, x0: number, x1: number): number
	local total, n = 0, 0
	for i = 0, 5 do
		for _, y in { 0.35, 0.5, 0.65 } do
			total += brightnessAt(c, x0 + (x1 - x0) * i / 5, H * y)
			n += 1
		end
	end
	return total / n
end

local ids: { [string]: boolean } = {}
for _, skin in HudSkins.LIST do
	assert(not ids[skin.id], `duplicate skin {skin.id}`)
	ids[skin.id] = true
	assert(BarArt.has(skin.id), `{skin.id} has no bar art`)
	assert(HudSkins.get(skin.id) == skin, "get")
	assert((skin.price > 0) == (skin.id ~= HudSkins.CLASSIC), `{skin.id} price`)
end
ok("every skin has art and a price, the classic one is free", ids[""] == true)
ok("the classic look and unknown skins can't be bought", HudSkins.forSale("") == nil and HudSkins.forSale("nope") == nil)

-- Seasonal skins come and go, the others are always there.
do
	local function at(month: number, day: number): number
		return os.time({ year = 2026, month = month, day = day, hour = 12 })
	end
	for _, skin in HudSkins.LIST do
		assert(HudSkins.onSale(skin, at(12, 25)), `{skin.name} not on sale at Christmas`)
		assert(HudSkins.onSale(skin, at(7, 1)) == (skin.season == nil), `{skin.name} in July`)
	end
	ok("the Christmas skin is only sold around Christmas", (HudSkins.get("christmas") :: HudSkins.Skin).season == "christmas")
end

local most, mostName = 0, ""
for _, skin in HudSkins.LIST do
	local canvas = BarArt.canvas()
	local worst = math.huge
	for _, mode in { "charging", "ready", "phase" } do
		for step = 0, 24 do
			local s = BarArt.newState()
			s.w, s.h = W, H
			s.t = step * 0.37 + 1000 * (step % 2)
			s.fill = if mode == "ready" then 1 else step / 24
			s.ready = if mode == "ready" then 1 else 0
			s.phase = if mode == "phase" then 1 else 0
			s.burst = if step % 3 == 0 then step * 0.02 else 100
			s.gain = if step % 5 == 0 then 1 else 0
			BarArt.paint(canvas, skin.id, s)
			if canvas.count > most then
				most, mostName = canvas.count, skin.name
			end
			for i = 1, canvas.count do
				local q = canvas.shapes[i]
				for _, v in { q.x, q.y, q.w, q.h, q.r, q.g, q.b, q.alpha, q.round, q.rot, q.ring, q.r2, q.g2, q.b2, q.alpha2 } do
					assert(v == v and math.abs(v) < 1e5, `{skin.name}: bad number`)
				end
				assert(math.max(q.alpha, if q.grad > 0 then q.alpha2 else 0) > 0 and q.alpha <= 1 and q.alpha2 >= 0 and q.alpha2 <= 1 and q.r <= 255 and q.g <= 255 and q.b <= 255 and math.max(q.r2, q.g2, q.b2) <= 255, `{skin.name}: bad colour`)
				-- The swelling outline fades as it goes, so only solid shapes count.
				if q.ring == 0 then
					local a = math.rad(q.rot)
					local hw = (math.abs(math.cos(a)) * q.w + math.abs(math.sin(a)) * q.h) / 2
					local hh = (math.abs(math.sin(a)) * q.w + math.abs(math.cos(a)) * q.h) / 2
					local where = `{skin.name} {mode} step {step}: ({q.x}, {q.y}) {q.w}x{q.h}`
					assert(q.x - hw >= -H * BarArt.REACH.side - 1 and q.x + hw <= W + H * BarArt.REACH.side + 1, "too wide, " .. where)
					assert(q.y - hh >= -H * BarArt.REACH.up - 1, "too high, " .. where)
					assert(q.y + hh <= H + H * BarArt.REACH.down + 1, "too low, " .. where)
				end
			end
			-- The end of the fill: clearly brighter on one side than on the other.
			if s.fill > 0.2 and s.fill < 0.8 then
				local x = W * s.fill
				local full, empty = patch(canvas, x - H * 2.5, x - H * 1), patch(canvas, x + H * 1, x + H * 2.5)
				worst = math.min(worst, (full + 0.05) / (empty + 0.05))
			end
		end
	end
	print(string.format("      %-12s filled part at least %.1fx as bright as the empty part", skin.name, worst))
	assert(worst >= 2.2, `{skin.name}: can't tell how full it is`)
end
print(`      most shapes: {most} ({mostName})`)
ok("every skin is readable and stays inside its space", true)
ok("never draws too many shapes", most <= BarArt.MAX_SHAPES)

-- The smoothed state: fills up, marks the moment it's full and the moment it goes off.
do
	local s = BarArt.newState()
	for _ = 1, 60 do
		BarArt.step(s, 1, true, false, 1 / 60)
	end
	ok("fills and lights up", s.fill == 1 and s.ready > 0.99 and s.burst > 0.9 and s.burst < 1.1)
	BarArt.step(s, 1, false, true, 1 / 60)
	ok("going off starts a new burst", s.burst == 0)
	for _ = 1, 60 do
		BarArt.step(s, 0, false, false, 1 / 60)
	end
	ok("drains and goes dark", s.fill == 0 and s.ready < 0.01 and s.phase < 0.01)
	BarArt.step(s, 0.5, false, false, 1 / 60)
	ok("a top-up flashes", s.gain == 1)
end

-- The shop demo loops through charging, ready and phase.
do
	local ready, phase = false, false
	for i = 0, 100 do
		local meter, full, phasing = BarArt.demo(i * BarArt.DEMO_SECONDS / 100)
		assert(meter >= 0 and meter <= 1 and not (full and phasing), "demo")
		ready, phase = ready or full, phase or phasing
	end
	ok("demo shows ready and phase", ready and phase)
end
