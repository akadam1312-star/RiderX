--!strict
-- The Dragon Rider win animation. Two eyes open in the dark under the road, gleam, and look
-- at you. The road shakes, three blows from below crack it, it goes quiet... and a giant
-- dragon (shared/DragonRide) bursts out, turns over in the sky and sweeps in behind you. You
-- hop onto its neck, it smashes through the gate, takes you round a loop and rears up over
-- its own coil. Power runs up it from tail to head, and it lets go a blast of fire under a
-- sky full of lightning. It stays there, rippling and spitting flames, until you ride on.
-- It is heavy: it slows as it climbs, drops fast, and everything it does shakes the camera.
-- Everything is measured from where you finished: (0, 0) is the ground there.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Brush = require("./Brush")
local Config = require(ReplicatedStorage.Shared.Config)
local DragonRide = require(ReplicatedStorage.Shared.DragonRide)
local Graphics = require("./Graphics")
local Ink = require(ReplicatedStorage.Shared.Ink)
local Shake = require(ReplicatedStorage.Shared.Shake)
local WinKit = require("./WinKit")
local World = require("./World")

local WinDragon = {}

local R = Config.Bike.wheelRadius
local clamp01 = WinKit.clamp01
local rng = WinKit.rng

local WAKE = 0.3 -- its eyes open a crack...
local GLARE = 0.95 -- ...and then all the way
local BLOWS = { 1.4, 1.78, 2.08 } -- it hits the road from below
local HUSH = 2.28 -- everything goes still
local RISE = 2.5 -- it comes out of the road
local FLIGHT = 3.5 -- seconds from there until it rears up
local SMASH = 0.09 -- time all but stops for this long as it hits the gate
local CHARGE = 0.85 -- power runs up its body for this long...
local BLAST = 1.5 -- ...and comes out as this much fire
local JOLT = 1.7 -- how hard the camera takes it all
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

	local veil = WinKit.newVeil(fx, ctx)
	local brush = Brush.new(fx.folder)
	local line = brush.line
	type Loose = { part: BasePart, piece: WinKit.GatePiece?, cf: CFrame, vel: Vector3, spin: Vector3, at: number? }
	local loose: { Loose } = {}
	local gate, gateAt = WinKit.takeGate(fx, ctx)
	local SMASHED = RISE + FLIGHT * DragonRide.when(path, path.pick + gateAt.X - ctx.x - 4 * k)
	local REARED = RISE + FLIGHT + 0.85 * SMASH
	local ROAR = REARED + CHARGE - 0.1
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
	local risen, picked, reared, swept, smashed, landed = false, false, false, false, false, false
	local lastHead = 0
	local blows = 0
	local quake = Shake.new()
	-- Bands of light running out along the road from each hit.
	local waves: { { x: number, at: number, size: number } } = {}
	local function hit(x: number, t: number, size: number)
		Shake.add(quake, 0.75 * size)
		Shake.kick(quake, 0, -70 * size)
		table.insert(waves, { x = x, at = t, size = size })
	end

	return function(t, dt)
		brush.start(ctx.x, ground)
		veil.Transparency = 1 - 0.68 * Ink.smooth(t / 0.7)
		-- How far along its head is, all but stopping as it hits the gate.
		local flown = t - RISE - 0.85 * math.clamp(t - SMASHED, 0, SMASH)
		local u = clamp01(flown / FLIGHT)
		local head = DragonRide.flight(path, u)
		if t < RISE then
			head = surface * clamp01((t - RISE + 0.12) / 0.12)
		end
		local rest = Ink.smooth((t - REARED + 0.4) / 1.2)
		local stopped = math.max(0, t - REARED + 0.22)
		local charge = clamp01((t - ROAR + CHARGE) / CHARGE)
		-- It draws its head back, throws it forward with the fire, and the blast pushes it back.
		local d = t - ROAR
		local blast = clamp01(d / 0.07) * Ink.smooth((BLAST - d) / 0.4)
		local back = if d < 0 then 7 * Ink.smooth((charge - 0.25) / 0.75) else 7 * math.exp(-20 * d) + (2.6 + 0.25 * math.sin(t * 61)) * blast * clamp01(d / 0.3)
		head -= back * k
		-- It opens up on its way out of the road and for the gate, and for good at the end.
		local bite = math.max(math.exp(-4 * math.abs(t - RISE - 0.25)), math.exp(-((head - path.pick - 4 * k) / (12 * k)) ^ 2))
		local roar = math.max(0.9 * bite, clamp01((d + 0.12) / 0.15) * (0.8 + 0.2 * math.sin(t * 2.1)))
		local spark = math.max(clamp01(1 - (t - RISE) / 1.2) * clamp01((t - RISE) * 20), 0.35 * u, charge * clamp01(1 - (d - 1.2) / 2))
		if t > RISE - 0.12 then
			DragonRide.draw(line, path, head, t, { sway = 0.9 * rest, roar = roar, charge = charge, spark = spark, stopped = stopped }, detail)
		end

		-- Its eyes: open a crack, blink, then wide open with a gleam. It looks round at you.
		if t > WAKE and t < RISE then
			local open = 0.22 * Ink.smooth((t - WAKE) / 0.2)
			if t > GLARE - 0.16 then
				open *= clamp01((GLARE - 0.06 - t) / 0.1)
			end
			if t > GLARE then
				local e = t - GLARE
				open = clamp01(e / 0.07) * (1 + 0.35 * math.exp(-7 * e) * math.cos(16 * e))
			end
			-- Down and narrow while it gathers itself, then up.
			local ready = Ink.smooth((t - HUSH) / 0.12)
			local go = clamp01((t - RISE + 0.1) / 0.1) ^ 2
			open *= 1 - 0.45 * ready
			local shudder = 0.35 * quake.trauma * math.sin(t * 47)
			local ey = -9.5 - 2 * ready + 9 * go + 0.4 * math.sin(t * 2)
			local glance = -Ink.smooth((t - GLARE - 0.12) / 0.12)
			DragonRide.eyes(line, hole + shudder * k, ey * k, 3, 2.9 * k * (1 + 0.12 * clamp01((t - GLARE) / 1.5) + 0.5 * go), open, glance, (t - GLARE) / 0.5, t, detail)
			-- The road over them glows red.
			Ink.sliver(line, hole - 17 * k, -0.7, hole + 17 * k, -0.7, 2, 0.7 * k, 0.8 * math.min(1, open), "eye", 10)
		end

		-- The rumble builds, blow by blow, and stops dead just before it comes.
		local rumble = if t < HUSH then Ink.smooth((t - GLARE) / (HUSH - GLARE)) else 0
		if rumble > 0 then
			quake.trauma = math.max(quake.trauma, 0.3 + 0.4 * rumble)
		elseif t >= HUSH and t < RISE then
			quake.trauma *= math.exp(-25 * dt)
		end
		if blows < #BLOWS and t >= BLOWS[blows + 1] then
			blows += 1
			hit(hole, t, 0.45 + 0.15 * blows)
			WinKit.spray(streaks, hole, 0.2, t, if detail then 8 + 5 * blows else 6, (26 + 9 * blows) * k, 0.5, math.pi - 0.5, 0.7, 60, { "hot", "ember", "eye" })
		end
		-- How long since the last blow, for what it throws up.
		local since = if blows > 0 and t < RISE then t - BLOWS[blows] else 9

		-- The road splits a bit more with every blow, and stays split.
		local crack = 0
		for i = 1, blows do
			crack += 0.33 * (1 - math.exp(-14 * (t - BLOWS[i])))
		end
		local cool = 1 - 0.75 * clamp01((t - RISE) / 2.5)
		if crack > 0 then
			for i = 1, 9 do
				local side = if i % 2 == 0 then 1 else -1
				local reach = (4 + 12 * Ink.hash(i, 31)) * k * crack
				Ink.sliver(line, hole + side * 0.3, 0.1, hole + side * reach, 0.1 + 0.25 * Ink.hash(i, 32), 2.2, 0.5 * k * cool, crack * cool, if i % 3 == 0 then "hot" elseif i % 3 == 1 then "ember" else "warm", 5, side * 0.5 * Ink.hash(i, 33))
			end
		end
		if t < RISE and blows > 0 then
			-- Light shining up through the cracks.
			for i = 1, if detail then 16 else 6 do
				local at = (Ink.hash(i, 35) - 0.5) * 16 * k * crack
				local tall = (6 + 12 * Ink.hash(i, 36)) * k * crack * (0.55 + 0.45 * math.exp(-5 * since))
				Ink.sliver(line, hole + at, 0, hole + at * 1.7, tall, 2.1, (0.25 + 0.45 * Ink.hash(i, 37)) * k, 0.45 * crack, if i % 2 == 0 then "ember" else "eye", if detail then 9 else 5)
			end
		end
		if t >= RISE and not risen then
			risen = true
			hit(hole, t, 1.3)
			WinKit.spray(streaks, hole, 0.5, t, if detail then 60 else 24, 86 * k, 0.35, math.pi - 0.35, 1.2, 45)
			for _, s in loose do
				if not s.piece then
					s.at = t
					s.part.Transparency = 0
				end
			end
		end
		for _, w in waves do
			local out = 1 - math.exp(-4.5 * (t - w.at))
			local far = 46 * k * out * math.min(1, w.size)
			if out < 0.97 then
				Ink.sliver(line, w.x - far, 0.2, w.x + far, 0.2, 2.4, 2 * w.size * (1 - out), 1 - out, "hot", 14)
			end
		end

		-- It goes through the gate head first.
		for _, g in lights do
			WinKit.fadeGate(g, clamp01(t / 0.5))
		end
		local nose = if t >= RISE then head - path.pick + 4 * k else -math.huge
		if not smashed and t >= SMASHED then
			smashed = true
			Shake.add(quake, 0.8)
			Shake.kick(quake, 75, 0)
		end
		for n, s in loose do
			local at = s.at
			if not at and s.piece and nose > s.cf.X - ctx.x then
				s.at = t
				at = t
				WinKit.spray(streaks, s.cf.X - ctx.x, s.cf.Y - ground, t, 1, 40, -0.4, 1.2, 0.6, 30)
			end
			if not at and t < RISE + 0.6 then
				-- Everything rattles, and jumps with each blow.
				local hop = math.max(0, 9 * since - 34 * since * since) * (0.4 + 0.6 * Ink.hash(n, 38)) * (if s.piece then 0.2 else k)
				local rattle = (if s.piece then 0.07 else 0.16) * quake.trauma
				if not s.piece then
					s.part.Transparency = if blows > 0 then 0 else 1
				end
				s.part.CFrame = s.cf * CFrame.new(rattle * math.sin(t * 71 + n * 2), hop + rattle * math.sin(t * 83 + n), 0) * CFrame.Angles(0, 0, hop * 0.25 * (Ink.hash(n, 39) - 0.5))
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
		local along = if t < RISE then -path.pick - neck else head - neck - path.pick -- past 0, its neck is under you
		if along < 0 then
			local settle = clamp01(t / 0.3)
			local hop = clamp01((along + neck + 5 * k) / (neck + 5 * k))
			local sx, sy = DragonRide.body(path, path.pick, 0, seat, t, 0)
			local e = Ink.smooth(hop)
			local y = R + drop * (1 - settle * settle)
			y += (sy - R) * e + 4.5 * k * 4 * hop * (1 - hop)
			-- The blows bounce you too.
			y += math.max(0, 6 * since - 26 * since * since) * (0.5 + 0.2 * blows)
			BikeView.setScale(bike, 1 + (BIG - 1) * e)
			BikeView.update(bike, ctx.x + sx * e, ground + y, lean * (1 - settle) + 0.35 * math.sin(math.pi * hop), 0, false, dt)
		else
			if not picked then
				picked = true
				BikeView.setScale(bike, BIG)
				Shake.add(quake, 0.45)
				Shake.kick(quake, 0, -40)
				BikeView.popPerfect(bike, 2)
				BikeView.sink(bike, 12)
			end
			local x, y = DragonRide.body(path, head, neck, seat, t, 0.9 * rest, stopped)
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

		-- It sweeps in so low that it rakes the road: sparks, and lines that glow a while.
		local nx, ny = DragonRide.body(path, head, 8 * k, 0, t, 0)
		if t > RISE and head > path.pick - 26 * k and stopped <= 0 then
			if not swept and head > path.pick - 10 * k then
				swept = true
				hit(nx, t, 0.8)
			end
			local claws = head - 25 * k -- its front feet
			local raked = clamp01((claws - path.pick + 14 * k) / (24 * k))
			if raked > 0 then
				local fade = clamp01(1 - (head - path.pick - 40 * k) / (60 * k))
				for i = 1, 3 do
					local from = (-14 + 1.5 * i) * k
					Ink.sliver(line, from, 0.1, from + 24 * k * raked, 0.1, 2.5 + 0.3 * i, 0.32 * k, fade, if i == 2 then "hot" else "ember", 8)
				end
				if raked < 1 then
					quake.trauma = math.max(quake.trauma, 0.4)
					WinKit.spray(streaks, (-14 + 24 * raked) * k, 0.3, t, if detail then 3 else 1, 46 * k, 1.7, 2.9, 0.6, 60, { "hot", "warm", "ember" })
				end
			end
			-- Dust pressed out from under it.
			if ny < 7 * k and detail then
				WinKit.spray(streaks, nx, 0.4, t, 1, 34 * k, 2.6, 3.1, 0.6, 6, { "edge", "belly" })
			end
		end
		-- Its weight comes down as it pulls up.
		if not landed and stopped > 0.08 then
			landed = true
			hit(12 * k, t, 0.7)
			WinKit.spray(streaks, 12 * k, 0.3, t, if detail then 10 else 4, 44 * k, 0.1, 0.5, 0.7, 20, { "edge", "belly", "hot" })
			WinKit.spray(streaks, 6 * k, 0.3, t, if detail then 10 else 4, 44 * k, math.pi - 0.5, math.pi - 0.1, 0.7, 20, { "edge", "belly", "hot" })
		end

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
		local mx, my, mz, a = DragonRide.mouth(path, head, t, 0.9 * rest, stopped)
		if charge > 0 and t < ROAR then
			local g = charge ^ 2
			for i = 1, if detail then 16 else 8 do
				local v = (t * 2.4 + Ink.hash(i, 81)) % 1
				local w = Ink.hash(i, 82) * 2 * math.pi
				local far = 15 * k * (1 - v)
				local near = math.max(0, far - 3 * k)
				Ink.sliver(line, mx + math.cos(w) * far, my + math.sin(w) * far, mx + math.cos(w) * near, my + math.sin(w) * near, mz + 1, 0.35 * k, g * v, if i % 2 == 0 then "warm" else "hot", 3)
			end
			quake.trauma = math.max(quake.trauma, 0.5 * g)
		end
		-- ...and out it comes.
		if t >= ROAR then
			if not reared then
				reared = true
				Shake.add(quake, 1)
				Shake.kick(quake, -80, 0)
				if not fx.wonAt then
					WinKit.showWon(fx)
				end
			end
			quake.trauma = math.max(quake.trauma, 0.62 * blast)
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

		local jx, jy, turn = Shake.step(quake, dt)
		local kx, ky = Shake.stepKick(quake, dt)
		local size = JOLT * (if low then 0.7 else 1)
		fx.jolt = Vector3.new((jx + kx) * size, (jy + ky) * size, turn * 0.8)

		-- Lean in to the eyes, jump back as it bursts out, lag along behind its flight, close in
		-- on its head while the power builds, then back from the blast.
		if low then
			-- Up a bit while the eyes are open under the road, and over to where the fire goes.
			fx.low = if t < RISE then 0.3 else nil
		end
		if t < RISE then
			local stare = Ink.smooth((t - WAKE + 0.1) / 0.5)
			local creep = clamp01((t - GLARE) / (HUSH - GLARE))
			fx.focus = Vector3.new(ctx.x + (12 + (if low then 0 else 14 + 4 * creep) * stare) * k, ground + (if low then 10 else 10 - 11 * stare), 0)
			fx.distance = if low then 86 else 84 - 22 * stare - 8 * creep
		else
			local close = if low then 0 else charge ^ 0.7 * (1 - Ink.smooth(d / 0.35))
			local hx, hy = DragonRide.body(path, head, 12 * k, 0, t, 0)
			local follow = if low then 0 else 0.2 * (1 - rest)
			fx.focus = Vector3.new(ctx.x + (12 + (if low then 14 else 5) * rest) * k + 20 * close + (hx - 12) * follow, ground + (if low then LOW else 18 + 9 * rest - 2 * close + (hy - 18) * follow), 0)
			fx.distance = if low then 86 else 104 + 8 * rest - 34 * close
		end
	end
end

return WinDragon
