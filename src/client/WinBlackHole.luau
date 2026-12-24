--!strict
-- The Black Hole win animation. A black hole with a blazing disc (shared/Accretion) opens
-- past the gate. It drags in the stars, slabs of road, the gate and then you, piece by
-- piece. The disc winds in, everything goes dark for a beat, and it blows up in a
-- supernova that throws you back out. A small star is left turning in the glow.
-- Everything is measured from where you finished: (0, 0) is the ground there.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Accretion = require(ReplicatedStorage.Shared.Accretion)
local BikeView = require("./BikeView")
local Brush = require("./Brush")
local Config = require(ReplicatedStorage.Shared.Config)
local Graphics = require("./Graphics")
local Ink = require(ReplicatedStorage.Shared.Ink)
local WinKit = require("./WinKit")
local World = require("./World")

local WinBlackHole = {}

local R = Config.Bike.wheelRadius
local clamp01 = WinKit.clamp01
local rng = WinKit.rng

local OPEN = 0.75 -- the hole has opened
local LIFT = 0.55 -- you start to slide
local TORN = 1.15 -- you come apart
local WIND = 2.3 -- the disc winds in
local DARK = 2.6 -- all gone
local NOVA = 2.8
local LANDED = 3.55
local STARS = 46
local SLABS = 16
local NOVA_TINTS: { Ink.Tint } = { "hot", "violet", "warm" }

function WinBlackHole.play(fx: WinKit.Show, ctx: WinKit.Context): WinKit.Step
	local bike = fx.bike
	local ground = WinKit.groundAt(ctx.level, ctx.x, ctx.y - R)
	local detail = not Graphics.isLow()
	local low = ctx.underHud == true
	local size = if low then 3.7 else 5.4
	local hx, hy = 21, if low then 9 else 13
	local hole = CFrame.new(ctx.x + hx, ground + hy, 0)
	local veil = WinKit.newVeil(fx, ctx)
	local brush = Brush.new(fx.folder)
	local line = brush.line
	local core = WinKit.neon("Core", Vector3.one, hole, Color3.new(0, 0, 0), fx.folder, Enum.PartType.Ball)
	core.Material = Enum.Material.SmoothPlastic
	core.Transparency = 1

	-- What falls in. `at` = when it lets go, `long` = how long it falls.
	type Falling = { part: BasePart, from: CFrame, size: Vector3, at: number, long: number, turns: number, clear: number }
	local falling: { Falling } = {}
	local function drop(part: BasePart, from: CFrame, partSize: Vector3, at: number, long: number, turns: number)
		table.insert(falling, { part = part, from = from, size = partSize, at = at, long = long, turns = turns, clear = part.Transparency })
	end
	local gate, gateAt = WinKit.takeGate(fx, ctx)
	local lights: { WinKit.GatePiece } = {}
	for _, g in WinKit.cutGate(fx, gate) do
		if WinKit.isLight(g) then
			table.insert(lights, g)
		else
			local from = gateAt * g.rel
			g.part.CFrame = from
			local far = (hole.Position - from.Position).Magnitude
			drop(g.part, from, g.size, 0.3 + 0.022 * far + rng:NextNumber(0, 0.12), 0.95, rng:NextNumber(0.55, 0.9))
		end
	end
	for i = 1, SLABS do
		local x = hx + (i - (SLABS + 1) / 2) * 2.6 + rng:NextNumber(-0.8, 0.8)
		local slab = Vector3.new(rng:NextNumber(0.8, 2.6), rng:NextNumber(0.3, 0.8), 1)
		local from = CFrame.new(ctx.x + x, WinKit.groundAt(ctx.level, ctx.x + x, ground) - 0.2, 1.4)
		local part = WinKit.neon("Slab", slab, from, if i % 3 == 0 then World.colors.crest else World.colors.track, fx.folder)
		drop(part, from, slab, 0.45 + 0.05 * math.abs(x - hx) + rng:NextNumber(0, 0.5), 1, rng:NextNumber(0.6, 1.1))
	end
	local fireball = WinKit.newFireball(fx, hole.Position, size * 1.5, if detail then 18 else 9)
	local torn = false
	local spat, landed = false, false
	local spin = 0
	local streaks: { WinKit.Streak } = {}
	local bx, by, angle = 0, ctx.y - ground, ctx.angle

	return function(t, dt)
		brush.start(ctx.x, ground)
		-- How big the hole is and how far its disc is out.
		local grow = clamp01(t / OPEN)
		local shut = clamp01((t - WIND) / (DARK - WIND))
		local r = size * (if grow < 1 then WinKit.easeOutBack(grow) else 1 + 0.03 * math.sin(t * 9)) * (1 - shut ^ 3)
		local spread = Ink.smooth((t - 0.15) / 0.7) * (1 - 0.75 * shut)
		spin += dt * (3.2 + 2.2 * clamp01((t - 1) / 1.3) + 26 * shut)
		local dark = if t < NOVA then 0.72 * Ink.smooth(t / 0.6) + 0.28 * shut else 0.72 - 0.3 * clamp01((t - NOVA) / 1.5)
		veil.Transparency = 1 - dark
		if t < DARK then
			core.Transparency = 0
			core.Size = Vector3.one * math.max(0.05, r * 2)
			Accretion.draw(line, hx, hy, 0, r, spin, spread, detail)
			-- Starlight, dragged round and in: slow far out, a blur close by.
			for i = 1, if detail then STARS else STARS // 2 do
				local pace = 0.25 + 0.35 * Ink.hash(i, 5)
				local u = (t * pace * (1 + shut) + Ink.hash(i, 6)) % 1
				local a = Ink.hash(i, 7) * 2 * math.pi
				local far = size * (4 + 9 * Ink.hash(i, 8))
				local px, py = Accretion.fall(math.cos(a) * far, math.sin(a) * far, u, 0.45)
				local qx, qy = Accretion.fall(math.cos(a) * far, math.sin(a) * far, math.min(1, u + 0.035), 0.45)
				local seen = math.sin(math.pi * u) * Ink.smooth(t / 0.5)
				Ink.sliver(line, hx + px, hy + py, hx + qx, hy + qy, -6, 0.2, 0.75 * seen, if i % 3 == 0 then "violet" else "hot", 3)
			end
		else
			core.Transparency = 1
		end

		for _, g in lights do
			WinKit.fadeGate(g, clamp01(t / 0.4))
		end

		-- You slide toward it, nose lifting, then come apart from the front.
		if t < TORN then
			local settle = clamp01(t / 0.3)
			local pull = clamp01((t - LIFT) / (TORN - LIFT))
			bx = 7 * pull ^ 2
			by = (ctx.y - ground) + (R - (ctx.y - ground)) * settle * settle + 4.5 * pull ^ 3
			angle = math.atan2(math.sin(ctx.angle), math.cos(ctx.angle)) * (1 - settle) + 0.5 * pull ^ 2
			local shiver = 0.12 * clamp01((t - 0.2) / 0.5)
			BikeView.update(bike, ctx.x + bx + shiver * math.sin(t * 83), ground + by + shiver * math.sin(t * 97), angle, 0, false, dt)
			if t > 0.3 and detail then
				-- Tyres scrabbling for grip.
				WinKit.spray(streaks, bx - 1.5, 0.3, t, 1, 26, 2.2, 3, 0.35, 30)
			end
		elseif not torn then
			torn = true
			local pieces = WinKit.copyBike(fx)
			local pivot = CFrame.new(ctx.x + bx, ground + by, 0) * CFrame.Angles(0, 0, angle)
			for _, pc in pieces do
				local ahead = clamp01((pc.rel.Position.X + 2.5) / 5)
				drop(pc.part, pivot * pc.rel, pc.size, TORN + 0.32 * (1 - ahead) + 0.04 * rng:NextNumber(0, 1), 0.8, 0.85)
			end
		end

		-- Everything that falls circles in and is drawn out long and thin.
		for _, f in falling do
			local u = clamp01((t - f.at) / f.long)
			if u <= 0 then
				continue
			elseif u >= 1 then
				f.part.Transparency = 1
				continue
			end
			local p = f.from.Position
			local px, py, _, stretch = Accretion.fall(p.X - hole.X, p.Y - hole.Y, u, f.turns)
			local qx, qy = Accretion.fall(p.X - hole.X, p.Y - hole.Y, math.min(1, u + 0.02), f.turns)
			local turn = Ink.smooth(u * 2.5)
			local way = math.atan2(qy - py, qx - px)
			local thin = 1 - 0.85 * u ^ 1.6
			f.part.CFrame = CFrame.new(hole.X + px, hole.Y + py, p.Z * (1 - u) + (size + 1) * u) * f.from.Rotation:Lerp(CFrame.Angles(0, 0, way), turn)
			f.part.Size = Vector3.new(f.size.X * thin * stretch, f.size.Y * thin, f.size.Z * thin)
			f.part.Transparency = f.clear + (1 - f.clear) * clamp01((u - 0.85) / 0.15)
			if px * px + py * py < r * r then
				f.part.Transparency = 1 -- over the edge
			end
		end

		-- A single point of light in the dark...
		if t >= WIND and t < NOVA then
			local g = clamp01((t - WIND) / (NOVA - WIND))
			local long = size * (0.6 + 1.8 * g ^ 3)
			Ink.sliver(line, hx - long, hy - long * Accretion.TILT, hx + long, hy + long * Accretion.TILT, 6, 0.4 * g, g, "hot", 9)
			fx.shakeUntil = math.max(fx.shakeUntil, os.clock() + 0.1 * g)
		end
		-- ...and it goes.
		if t >= NOVA then
			if not spat then
				spat = true
				for _, f in falling do
					f.part:Destroy()
				end
				table.clear(falling)
				WinKit.shake(fx, 0.75)
				WinKit.spray(streaks, hx, hy, t, if detail then 70 else 30, 105, 0, 2 * math.pi, 1.5, 7, { "hot", "warm", "violet", "edge" })
				BikeView.setVisible(bike, true)
			end
			WinKit.impactFrame(fx, t, NOVA)
			local age = t - NOVA
			-- Jets out of both ends, straight through the disc.
			local jet = math.max(0, 1.05 * math.exp(-1.9 * age) - 0.05) * clamp01(age / 0.05)
			local up = Accretion.TILT + math.pi / 2
			local reach = 95 * (1 - math.exp(-9 * age))
			local jx, jy = math.cos(up) * reach, math.sin(up) * reach
			local count = if detail then 14 else 9
			Ink.sliver(line, hx - jx, hy - jy, hx + jx, hy + jy, -4, 9 * jet, 0.22 * jet, "violet", count)
			Ink.sliver(line, hx - jx, hy - jy, hx + jx, hy + jy, -3.8, 4 * jet, 0.5 * jet, "warm", count)
			Ink.sliver(line, hx - jx, hy - jy, hx + jx, hy + jy, -3.6, 1.6 * jet, jet, "hot", count)
			-- Shock waves: a wide flat one along the disc and rays all round.
			local rings = if detail then 52 else 28
			local flat = 1 - math.exp(-2.6 * age)
			Ink.ring(line, hx, hy, 3, 88 * flat, 88 * flat * Accretion.FLAT, Accretion.TILT, 1.5 * (1 - flat) + 0.1, 1 - flat, "hot", rings)
			Ink.ring(line, hx, hy, 2.8, 74 * flat, 74 * flat * Accretion.FLAT, Accretion.TILT, 1.5 * (1 - flat), 0.6 * (1 - flat), "violet", rings)
			Ink.rays(line, hx, hy, -3, 90, age / 0.9, if detail then 38 else 18, 0.95, NOVA_TINTS)
			fireball(age)
			-- The white-hot heart of it, cooling to a small star with a thin disc of its own.
			local heart = size * (0.16 + 1.3 * math.exp(-5 * age))
			local glow = 0.85 + 0.15 * math.sin(t * 5)
			core.Transparency = 0
			core.Material = Enum.Material.Neon
			core.Color = Color3.fromRGB(255, 248, 232)
			core.Size = Vector3.one * 2 * heart * glow
			local left = Ink.smooth((age - 0.35) / 0.8)
			local flare = size * 1.7 * left * glow
			local tc, ts = math.cos(Accretion.TILT), math.sin(Accretion.TILT)
			Ink.sliver(line, hx + ts * flare, hy - tc * flare, hx - ts * flare, hy + tc * flare, 2, 0.3, left, "hot", 8)
			Ink.sliver(line, hx + ts * flare * 0.6, hy - tc * flare * 0.6, hx - ts * flare * 0.6, hy + tc * flare * 0.6, 1.9, 1, 0.45 * left, "violet", 8)
			for i = 1, if detail then 34 else 16 do
				local far = Ink.hash(i, 11)
				local rad = size * (0.75 + 1.9 * far) * (0.4 + 0.6 * left)
				local a = Ink.hash(i, 12) * 2 * math.pi + t * 2.6 / (0.6 + 2 * far)
				local b = a + 0.5
				local c, s = math.cos(Accretion.TILT), math.sin(Accretion.TILT)
				local ax, ay = math.cos(a) * rad, math.sin(a) * rad * 0.22
				local cx, cy = math.cos(b) * rad, math.sin(b) * rad * 0.22
				Ink.sliver(line, hx + ax * c - ay * s, hy + ax * s + ay * c, hx + cx * c - cy * s, hy + cx * s + cy * c, if math.sin(a) < 0 then 3 else -3, 0.24, 0.8 * left, if i % 3 == 0 then "hot" elseif i % 3 == 1 then "violet" else "warm", 3)
			end

			-- You, thrown clear, trailing light.
			local u = clamp01((t - NOVA - 0.04) / (LANDED - NOVA - 0.04))
			local x = hx * (1 - u)
			local floor = WinKit.groundAt(ctx.level, ctx.x + x, ground) - ground
			local y = hy + (floor + R - hy) * u + 11 * 4 * u * (1 - u)
			BikeView.setScale(bike, 0.2 + 0.8 * math.min(1, WinKit.easeOutBack(math.min(1, u * 1.3))))
			local hit = t - LANDED
			BikeView.update(bike, ctx.x + x, ground + y, 4 * math.pi * (1 - Ink.smooth(u)), 0, false, dt)
			if u < 1 then
				WinKit.spray(streaks, x, y, t, 2, 14, 0, 2 * math.pi, 0.7, 8, { "hot", "warm" })
			elseif not landed then
				landed = true
				BikeView.sink(bike, 16)
				BikeView.popPerfect(bike, 3)
				WinKit.shake(fx, 0.35)
				WinKit.spray(streaks, 0, 0.3, t, 16, 48, 0.08, 0.7, 0.8, 40)
				WinKit.spray(streaks, 0, 0.3, t, 16, 48, math.pi - 0.7, math.pi - 0.08, 0.8, 40)
				if not fx.wonAt then
					WinKit.showWon(fx)
				end
			end
			if hit >= 0 then
				local w = 1 - math.exp(-5 * hit)
				Ink.sliver(line, -34 * w, 0.15, 34 * w, 0.15, 2, 1.3 * (1 - w), 1 - w, "hot", 12)
			end
		end
		WinKit.drawStreaks(line, streaks, t, dt)
		brush.finish()

		-- The camera is drawn in too, and thrown back by the blast.
		local inward = Ink.smooth((t - 0.4) / 2)
		if t < NOVA then
			fx.focus = Vector3.new(ctx.x + 11 + 6 * inward, ground + (if low then 27 else 11), 0)
			fx.distance = if low then 84 else 88 - 22 * inward
		else
			fx.focus = Vector3.new(ctx.x + 11, ground + (if low then 27 else 11.5), 0)
			fx.distance = if low then 84 else 92
		end
	end
end

return WinBlackHole
