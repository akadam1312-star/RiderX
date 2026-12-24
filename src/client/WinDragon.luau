--!strict
-- The Dragon Rider win animation. The road cracks open ahead of you and a giant dragon
-- (shared/DragonRide) bursts out of it, turns over in the sky and sweeps in behind you. You
-- hop onto its neck, it smashes through the gate, takes you round a loop and rears up over
-- its own coil. Power runs up it from tail to head, and it lets go a blast of fire under a
-- sky full of lightning. It stays there, rippling and spitting flames, until you ride on.
-- Everything is measured from where you finished: (0, 0) is the ground there.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Brush = require("./Brush")
local Config = require(ReplicatedStorage.Shared.Config)
local DragonRide = require(ReplicatedStorage.Shared.DragonRide)
local Graphics = require("./Graphics")
local Ink = require(ReplicatedStorage.Shared.Ink)
local WinKit = require("./WinKit")
local World = require("./World")

local WinDragon = {}

local R = Config.Bike.wheelRadius
local clamp01 = WinKit.clamp01
local rng = WinKit.rng

local RISE = 0.55 -- it comes out of the road
local FLIGHT = 3.2 -- seconds from there until it rears up
local CHARGE = 0.75 -- power runs up its body for this long...
local BLAST = 1.5 -- ...and comes out as this much fire
local SLABS = 16
local ROAR_TINTS: { Ink.Tint } = { "hot", "ember", "warm" }
local LOW = 27 -- on a level finish: this far above the road, so it all stays under the numbers
local BIG = 1.45 -- you grow this much on its neck, to be seen against it

function WinDragon.play(fx: WinKit.Show, ctx: WinKit.Context): WinKit.Step
	local bike = fx.bike
	local ground = WinKit.groundAt(ctx.level, ctx.x, ctx.y - R)
	local detail = not Graphics.isLow()
	local low = ctx.underHud == true
	local k = if low then 0.52 else 1
	local path = DragonRide.path(k)
	local neck = DragonRide.NECK * k
	local seat = DragonRide.halfAt(path, neck) + R * BIG * 0.95
	local surface = path.surface
	local hole = DragonRide.body(path, surface, 0, 0, 0, 0) -- where it comes up
	local REARED = RISE + FLIGHT
	local ROAR = REARED + CHARGE - 0.35

	local veil = WinKit.newVeil(fx, ctx)
	local brush = Brush.new(fx.folder)
	local line = brush.line
	type Loose = { part: BasePart, piece: WinKit.GatePiece?, cf: CFrame, vel: Vector3, spin: Vector3, at: number? }
	local loose: { Loose } = {}
	local gate, gateAt = WinKit.takeGate(fx, ctx)
	local lights: { WinKit.GatePiece } = {}
	for _, g in WinKit.cutGate(fx, gate) do
		if WinKit.isLight(g) then
			table.insert(lights, g)
		else
			local cf = gateAt * g.rel
			g.part.CFrame = cf
			table.insert(loose, {
				part = g.part,
				piece = g,
				cf = cf,
				vel = Vector3.new(rng:NextNumber(25, 65), rng:NextNumber(4, 42), rng:NextNumber(-6, 6)),
				spin = Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(-7, 7), rng:NextNumber(-12, 12)),
			})
		end
	end
	-- Slabs of road, lying where it will come up.
	for i = 1, SLABS do
		local x = hole + (i - (SLABS + 1) / 2) * 0.8 * k
		local size = Vector3.new(rng:NextNumber(0.8, 2.6), rng:NextNumber(0.4, 1), 1.2) * k
		local p = WinKit.neon("Slab", size, CFrame.new(ctx.x + x, ground - 0.4, 1), if i % 3 == 0 then World.colors.crest else World.colors.track, fx.folder)
		p.Transparency = 1
		table.insert(loose, {
			part = p,
			piece = nil,
			cf = p.CFrame,
			vel = Vector3.new((x - hole) * rng:NextNumber(2, 6), rng:NextNumber(26, 62) * math.sqrt(k), rng:NextNumber(-4, 8)),
			spin = Vector3.new(rng:NextNumber(-5, 5), rng:NextNumber(-5, 5), rng:NextNumber(-10, 10)),
		})
	end
	local streaks: { WinKit.Streak } = {}
	local lean = math.atan2(math.sin(ctx.angle), math.cos(ctx.angle))
	local drop = math.max(0, ctx.y - R - ground)
	local risen, picked, reared = false, false, false
	local lastHead = 0

	return function(t, dt)
		brush.start(ctx.x, ground)
		veil.Transparency = 1 - 0.68 * Ink.smooth(t / 0.7)
		-- How far along its head is: out like a shot, steady round the loop, then easing up.
		local u = clamp01((t - RISE) / FLIGHT)
		local head = surface + (path.finish - surface) * (1 - (1 - u) ^ 1.45)
		if t < RISE then
			head = surface * clamp01(t / RISE) ^ 3
		end
		local rest = Ink.smooth((t - REARED + 0.7) / 1.2)
		local charge = clamp01((t - ROAR + CHARGE) / CHARGE)
		-- It opens up on its way out of the road and for the gate, and for good at the end.
		local bite = math.max(math.exp(-4 * math.abs(t - RISE - 0.25)), math.exp(-((head - path.pick - 4 * k) / (12 * k)) ^ 2))
		local roar = math.max(0.9 * bite, clamp01((t - ROAR + 0.12) / 0.15) * (0.8 + 0.2 * math.sin(t * 2.1)))
		local spark = math.max(clamp01(1 - (t - RISE) / 1.2) * clamp01((t - RISE) * 20), 0.35 * u, charge * clamp01(1 - (t - ROAR - 1.2) / 2))
		DragonRide.draw(line, path, head, t, { sway = 0.9 * rest, roar = roar, charge = charge, spark = spark }, detail)

		-- The road splits before it comes, and stays split.
		local crack = clamp01(t / RISE)
		local cool = 1 - 0.75 * clamp01((t - RISE) / 2.5)
		for i = 1, 7 do
			local side = if i % 2 == 0 then 1 else -1
			local reach = (3 + 9 * Ink.hash(i, 31)) * k * crack
			Ink.sliver(line, hole + side * 0.3, 0.1, hole + side * reach, 0.1 + 0.25 * Ink.hash(i, 32), 2.2, 0.5 * k * cool, crack * cool, if i % 3 == 0 then "hot" else "warm", 5, side * 0.5 * Ink.hash(i, 33))
		end
		if t < RISE then
			-- Two eyes open in the dark under it.
			local e = Ink.smooth((t - 0.08) / 0.15) * (1 - clamp01((t - RISE + 0.12) / 0.12))
			local ey = (-9 + 4 * crack ^ 2) * k
			for side = -1, 1, 2 do
				local x = hole + side * 2.2 * k
				Ink.sliver(line, x - side * 1.3 * k, ey - 0.5 * k, x + side * 1.3 * k, ey + 0.6 * k, 3, 0.9 * k * e, e, "eye", 5)
				Ink.sliver(line, x - side * 0.6 * k, ey - 0.2 * k, x + side * 0.6 * k, ey + 0.3 * k, 3.1, 0.35 * k * e, e, "hot", 3)
			end
			fx.shakeUntil = math.max(fx.shakeUntil, os.clock() + 0.18 * crack)
			if t > 0.15 then
				WinKit.spray(streaks, hole + rng:NextNumber(-4, 4) * k, 0.2, t, 1, 40 * k, 1.1, 2, 0.6, 50, { "hot", "warm" })
			end
		elseif not risen then
			risen = true
			WinKit.shake(fx, 0.5)
			WinKit.spray(streaks, hole, 0.5, t, if detail then 46 else 20, 78 * k, 0.35, math.pi - 0.35, 1.2, 45)
			for _, s in loose do
				if not s.piece then
					s.at = t
					s.part.Transparency = 0
				end
			end
		end
		if risen then
			local w = 1 - math.exp(-4.5 * (t - RISE))
			Ink.sliver(line, hole - 46 * k * w, 0.2, hole + 46 * k * w, 0.2, 2.4, 2 * (1 - w), 1 - w, "hot", 14)
		end

		-- It goes through the gate head first.
		for _, g in lights do
			WinKit.fadeGate(g, clamp01(t / 0.5))
		end
		local nose = head - path.pick + 4 * k
		for _, s in loose do
			local at = s.at
			if not at and s.piece and nose > s.cf.X - ctx.x then
				s.at = t
				at = t
				WinKit.spray(streaks, s.cf.X - ctx.x, s.cf.Y - ground, t, 1, 40, -0.4, 1.2, 0.6, 30)
			end
			if at then
				s.vel -= Vector3.new(0, 55 * dt, 0)
				s.cf = (s.cf + s.vel * dt) * CFrame.Angles(s.spin.X * dt, s.spin.Y * dt, s.spin.Z * dt)
				s.part.CFrame = s.cf
				local fade = clamp01((t - at - 0.6) / 0.9)
				if s.piece then
					WinKit.fadeGate(s.piece, fade)
				else
					s.part.Transparency = fade
				end
			end
		end

		-- You wait for it, hop as it comes under you, and ride its neck from there.
		local along = head - neck - path.pick -- past 0, its neck is under you
		if along < 0 then
			local settle = clamp01(t / 0.3)
			local hop = clamp01((along + neck + 5 * k) / (neck + 5 * k))
			local sx, sy = DragonRide.body(path, path.pick, 0, seat, t, 0)
			local e = Ink.smooth(hop)
			local y = R + drop * (1 - settle * settle)
			y += (sy - R) * e + 4.5 * k * 4 * hop * (1 - hop)
			BikeView.setScale(bike, 1 + (BIG - 1) * e)
			BikeView.update(bike, ctx.x + sx * e, ground + y, lean * (1 - settle) + 0.35 * math.sin(math.pi * hop), 0, false, dt)
		else
			if not picked then
				picked = true
				BikeView.setScale(bike, BIG)
				WinKit.shake(fx, 0.25)
				BikeView.popPerfect(bike, 2)
				BikeView.sink(bike, 12)
			end
			local x, y = DragonRide.body(path, head, neck, seat, t, 0.9 * rest)
			local moving = (head - lastHead) / math.max(dt, 1e-3) > 6
			BikeView.update(bike, ctx.x + x, ground + y, DragonRide.angle(path, head, neck), if moving then 99 else 0, false, dt)
			if moving and detail then
				-- Light torn off its back in the wind.
				local bx, by = DragonRide.body(path, head, neck + rng:NextNumber(4, 40) * k, seat, t, 0)
				if by > 0 then
					WinKit.spray(streaks, bx, by, t, 1, 12, 0, 2 * math.pi, 0.7, 4, { "edge", "warm" })
				end
			end
		end
		lastHead = head

		-- Lightning in the sky as it comes out, and as it lets go.
		for _, at in { RISE, ROAR } do
			local age = t - at
			if age > 0 and age < 0.42 then
				local beat = math.floor(age * 14)
				for i = 1, if detail then 3 else 1 do
					local x = hole + (Ink.hash(i, at * 10 + beat // 2) - 0.6) * 110 * k
					Ink.bolt(line, x + 9 * k, 80 * k, x, 0, -6.5, 0.8 * k, 0.9 * (1 - age / 0.42), if i == 1 then "hot" else "edge", 14, 0.045, beat + i * 7 + math.floor(at * 10))
				end
			end
		end

		-- Reared up: light gathers in its mouth...
		local mx, my, mz, a = DragonRide.mouth(path, head, t, 0.9 * rest)
		if charge > 0 and t < ROAR then
			local g = charge ^ 2
			for i = 1, if detail then 16 else 8 do
				local v = (t * 2.4 + Ink.hash(i, 81)) % 1
				local w = Ink.hash(i, 82) * 2 * math.pi
				local far = 15 * k * (1 - v)
				local near = math.max(0, far - 3 * k)
				Ink.sliver(line, mx + math.cos(w) * far, my + math.sin(w) * far, mx + math.cos(w) * near, my + math.sin(w) * near, mz + 1, 0.35 * k, g * v, if i % 2 == 0 then "warm" else "hot", 3)
			end
			fx.shakeUntil = math.max(fx.shakeUntil, os.clock() + 0.12 * g)
		end
		-- ...and out it comes.
		if t >= ROAR then
			if not reared then
				reared = true
				WinKit.shake(fx, 0.9)
				if not fx.wonAt then
					WinKit.showWon(fx)
				end
			end
			local d = t - ROAR
			local blast = clamp01(d / 0.07) * Ink.smooth((BLAST - d) / 0.4)
			DragonRide.blast(line, mx, my, mz + 1, a, 74 * k, 13 * k, t, blast, detail)
			-- Then it spits flames now and again.
			if d > BLAST then
				DragonRide.fire(line, mx, my, mz + 1, a, 30 * k, t, Ink.smooth(1.6 * math.sin((d - BLAST) * 1.7 - 1.4)), detail)
			end
			if d < BLAST - 0.3 then
				WinKit.spray(streaks, mx, my, t, if detail then 2 else 1, 90 * k, a - 0.35, a + 0.35, 0.8, 10, { "warm", "ember", "hot" })
			end
			Ink.rays(line, mx, my, -5.2, 66 * k, d / 0.8, if detail then 30 else 14, 0.9 * k, ROAR_TINTS)
			-- Embers rising round it.
			for i = 1, if detail then 24 else 10 do
				local v = (t * (0.2 + 0.16 * Ink.hash(i, 41)) + Ink.hash(i, 42)) % 1
				local x = (Ink.hash(i, 43) * 80 - 25) * k + 2 * math.sin(t + i)
				Ink.sliver(line, x, 34 * k * v, x + 0.3, 34 * k * v + 1, 6, 0.26, clamp01(d) * math.sin(math.pi * v), if i % 2 == 0 then "warm" else "edge", 2)
			end
		end
		WinKit.impactFrame(fx, t, ROAR)
		WinKit.drawStreaks(line, streaks, t, dt)
		brush.finish()

		-- Close in on its head while the power builds, then back from the blast.
		local close = if low then 0 else charge ^ 0.7 * (1 - Ink.smooth((t - ROAR) / 0.35))
		fx.focus = Vector3.new(ctx.x + (12 + 5 * rest) * k + 20 * close, ground + (if low then LOW else 18 + 9 * rest - 2 * close), 0)
		fx.distance = if low then 86 else 104 + 8 * rest - 34 * close
	end
end

return WinDragon
