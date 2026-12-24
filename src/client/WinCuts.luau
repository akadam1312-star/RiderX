--!strict
-- The Thousand Cuts win animation. You roll back as the colour drains away, and you are
-- gone: everything is black and white on red (client/WinInk), and a cut goes through the
-- gate, then another, then a storm of them (shared/CutStorm). You slide to a stop past it
-- with your back turned, and the camera closes in on you. Nothing happens for a beat. Then
-- it pulls back out, the gate slides apart along the cuts, and it all shatters: the gate,
-- the red and the black and white. The colours are back.
-- Everything is measured from where you finished: (0, 0) is the ground there.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Brush = require("./Brush")
local Config = require(ReplicatedStorage.Shared.Config)
local CutStorm = require(ReplicatedStorage.Shared.CutStorm)
local Graphics = require("./Graphics")
local Ink = require(ReplicatedStorage.Shared.Ink)
local LevelArt = require(ReplicatedStorage.Shared.LevelArt)
local WinKit = require("./WinKit")
local WinInk = require("./WinInk")
local World = require("./World")

local WinCuts = {}

local R = Config.Bike.wheelRadius
local clamp01 = WinKit.clamp01
local rng = WinKit.rng

local BACK = 17 -- you roll back this far
local READY = 0.45
local GO = 0.8
local HOLD = 1.15 -- the close look at you, with the camera's way in
local CLOSE = 13.5 -- how near the camera comes
local CLOSE_LOW = 29 -- and on a level finish, where you have to fit under the numbers
local FOCUS_LINES = 28 -- comic-page lines pointing at you
local BLAST_TINTS: { Ink.Tint } = { "hot", "edge", "warm" }
local SHARDS = 26 -- splinters of the air itself

function WinCuts.play(fx: WinKit.Show, ctx: WinKit.Context): WinKit.Step
	local bike = fx.bike
	local ground = WinKit.groundAt(ctx.level, ctx.x, ctx.y - R)
	local detail = not Graphics.isLow()
	local low = ctx.underHud == true
	local gate, gateAt = WinKit.takeGate(fx, ctx)
	local mx, my = gateAt.X - ctx.x + LevelArt.GATE_WIDTH / 2, LevelArt.GATE_HEIGHT * 0.52
	local cuts = CutStorm.new(mx, my, LevelArt.GATE_HEIGHT)
	-- The first one is you, straight through.
	cuts[1].x, cuts[1].y, cuts[1].angle, cuts[1].half, cuts[1].bend = mx - 3, 2.2, 0, 19, 0
	local BACKED = GO + CutStorm.length(cuts) + 0.12 -- you're back
	local OUT = BACKED + HOLD -- the camera pulls back
	local LET_GO = OUT + 0.25 -- the gate slides apart
	local BLOW = LET_GO + 0.4
	local PARKED = mx + 20

	local veil = WinKit.newVeil(fx, ctx)
	local ink = WinInk.new(fx, veil, ctx.x + mx + 6, ground + (if low then 20 else 10), detail)
	local inked = false
	fx.quick = 13
	local brush = Brush.new(fx.folder)
	local line = brush.line
	type Chunk = { piece: WinKit.GatePiece, cf: CFrame, slide: Vector3, vel: Vector3, spin: Vector3 }
	local chunks: { Chunk } = {}
	local lights: { WinKit.GatePiece } = {}
	for _, g in WinKit.cutGate(fx, gate) do
		if WinKit.isLight(g) then
			table.insert(lights, g)
			continue
		end
		local cf = gateAt * g.rel
		g.part.CFrame = cf
		local x, y = cf.X - ctx.x, cf.Y - ground
		local sx, sy = CutStorm.slide(cuts, x, y)
		local out = Vector3.new(x - mx, y - my + 3, 0)
		table.insert(chunks, {
			piece = g,
			cf = cf,
			slide = Vector3.new(sx, sy, 0) * 4,
			vel = out.Unit * rng:NextNumber(24, 62) + Vector3.new(0, 12, rng:NextNumber(-3, 14)),
			spin = Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(-7, 7), rng:NextNumber(-12, 12)),
		})
	end
	-- Specks hanging still in the air while time stands still.
	type Shard = { part: BasePart, cf: CFrame, vel: Vector3, spin: Vector3 }
	local shards: { Shard } = {}
	for i = 1, if detail then SHARDS else SHARDS // 2 do
		local a, far = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(2, 13)
		local cf = CFrame.new(ctx.x + mx + math.cos(a) * far * 1.3, ground + math.max(1, my + math.sin(a) * far), rng:NextNumber(0, 4)) * CFrame.Angles(0, 0, rng:NextNumber(0, 6))
		local p: BasePart = Instance.new("WedgePart")
		p.Name = "Splinter"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = World.colors.outline:Lerp(Color3.new(1, 1, 1), rng:NextNumber(0.1, 0.7))
		-- A wedge's slope faces its side: turn it to face you.
		p.Size = Vector3.new(0.08, rng:NextNumber(0.8, 3), rng:NextNumber(0.5, 1.6))
		p.CFrame = cf * CFrame.Angles(0, math.pi / 2, 0)
		p.Transparency = 1
		p.Parent = fx.folder
		table.insert(shards, {
			part = p,
			cf = cf,
			vel = Vector3.new(math.cos(a), math.sin(a), 0) * rng:NextNumber(14, 48) + Vector3.new(0, 10, rng:NextNumber(0, 16)),
			spin = Vector3.new(rng:NextNumber(-6, 6), rng:NextNumber(-6, 6), rng:NextNumber(-8, 8)),
		})
	end

	local fireball = WinKit.newFireball(fx, Vector3.new(ctx.x + mx, ground + my, -1), 9, if detail then 26 else 12)
	local focusLines = if detail then FOCUS_LINES else FOCUS_LINES // 2
	-- Long clean points, seen too close up for strokes: two wedges back to back, from the
	-- tip at (ax, ay) to a base `width` wide at (bx, by).
	local spikes: { BasePart } = {}
	local spikesUsed = 0
	local function spike(ax: number, ay: number, bx: number, by: number, z: number, width: number, alpha: number, black: boolean)
		local back = Vector3.new(bx - ax, by - ay, 0)
		if alpha <= 0.01 or back.Magnitude < 0.05 then
			return
		end
		local long = back.Magnitude
		back = back.Unit
		local middle = Vector3.new(ctx.x + (ax + bx) / 2, ground + (ay + by) / 2, z)
		for side = -1, 1, 2 do
			spikesUsed += 1
			local p = spikes[spikesUsed]
			if not p then
				p = Instance.new("WedgePart") :: BasePart
				p.Name = "Spike"
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				p.CastShadow = false
				p.Parent = fx.folder
				spikes[spikesUsed] = p
			end
			local up = Vector3.new(-back.Y, back.X, 0) * side
			local half = math.max(0.05, width / 2)
			p.Material = if black then Enum.Material.SmoothPlastic else Enum.Material.Neon
			p.Color = if black then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
			p.Size = Vector3.new(0.05, half, long)
			p.CFrame = CFrame.fromMatrix(middle + up * half / 2, up:Cross(back), up, back)
			p.Transparency = 1 - alpha
		end
	end
	local streaks: { WinKit.Streak } = {}
	local lean = math.atan2(math.sin(ctx.angle), math.cos(ctx.angle))
	local nextCut = 1
	local blinkUntil = 0
	local gone, back, blown = false, false, false
	local function ride(x: number, lift: number, angle: number, dt: number)
		BikeView.update(bike, ctx.x + x, WinKit.groundAt(ctx.level, ctx.x + x, ground) + R + lift, angle, 0, false, dt)
	end

	return function(t, dt)
		brush.start(ctx.x, ground)
		spikesUsed = 0
		local still = Ink.smooth((t - 0.25) / 0.4) * (1 - Ink.smooth((t - LET_GO) / 0.5))
		if t < GO then
			veil.Transparency = 1 - (0.55 * Ink.smooth(t / 0.5) + 0.35 * still)
			ink.drain(Ink.smooth((t - 0.1) / 0.45))
		elseif t < BLOW then
			if not inked then
				inked = true
				ink.on()
			end
		else
			if inked then
				inked = false
				ink.off()
			end
			veil.Transparency = 0.4 + 0.35 * Ink.smooth((t - BLOW) / 1.2)
			ink.shatter(t - BLOW)
		end
		for _, g in lights do
			WinKit.fadeGate(g, clamp01((t - 0.3) / 0.3))
		end

		if t < GO then
			-- Back for a run-up, nose down, engine screaming.
			local u = Ink.smooth(t / READY)
			local crouch = clamp01((t - READY) / 0.15)
			ride(-BACK * u + 0.08 * crouch * math.sin(t * 90), math.max(0, ctx.y - R - ground) * (1 - clamp01(t / 0.3) ^ 2), lean * (1 - u) - 0.05 * crouch, dt)
			if crouch > 0 then
				bike.wheelSpin += 50 * dt
				WinKit.spray(streaks, -BACK - 1.7, 0.2, t, if detail then 2 else 1, 30, 2.4, 3.05, 0.4, 20, { "hot", "warm" })
				-- A glint just before you go.
				local g = math.sin(math.pi * clamp01((t - GO + 0.24) / 0.24))
				local nx, ny = -BACK + 2.6, R + 0.5
				Ink.sliver(line, nx - 7 * g, ny - 1.4 * g, nx + 7 * g, ny + 1.4 * g, 4, 0.4 * g, 1, "hot", 8)
				Ink.sliver(line, nx - 0.7 * g, ny + 3 * g, nx + 0.7 * g, ny - 3 * g, 4, 0.3 * g, 1, "hot", 6)
			end
		elseif t < BACKED then
			if not gone then
				gone = true
				BikeView.setVisible(bike, false)
			end
			-- You show for a blink at the end of each cut.
			while nextCut <= #cuts and t - GO >= cuts[nextCut].at + 0.04 do
				local c = cuts[nextCut]
				local ax, ay, bx, by = CutStorm.ends(c)
				if nextCut % 2 == 0 then
					ax, ay, bx, by = bx, by, ax, ay
				end
				local x, y = ax + (bx - ax) * 0.86, math.max(R, ay + (by - ay) * 0.86)
				BikeView.setVisible(bike, true)
				BikeView.update(bike, ctx.x + x, ground + y, math.atan2(by - ay, bx - ax), 0, false, dt)
				blinkUntil = t + (if nextCut == 1 then 0.12 else 0.06)
				WinKit.spray(streaks, c.x, c.y, t, if detail then 5 else 2, 60, c.angle - 0.3, c.angle + 0.3, 0.35, 0, { "hot", "ink" })
				WinKit.spray(streaks, c.x, c.y, t, if detail then 5 else 2, 60, c.angle + math.pi - 0.3, c.angle + math.pi + 0.3, 0.35, 0, { "hot", "ink" })
				WinKit.shake(fx, 0.08)
				nextCut += 1
			end
			if t > blinkUntil then
				BikeView.setVisible(bike, false)
			end
		else
			if not back then
				back = true
				BikeView.setVisible(bike, true)
				BikeView.popPerfect(bike)
			end
			-- Sliding to a stop, back wheel out, sparks off the tyres.
			local d = t - BACKED
			local slide = 1 - math.exp(-6 * d)
			ride(PARKED - 9 + 9 * slide, 0, 0.12 * math.exp(-5 * d) * math.cos(d * 16), dt)
			if d < 0.4 then
				WinKit.spray(streaks, PARKED - 10.5 + 9 * slide, 0.15, t, if detail then 3 else 1, 34 * (1 - d), 0.1, 0.9, 0.5, 45, { "hot" })
			end
		end

		-- The cuts stay in the air as hairlines, flare up as they let go, and are gone.
		local flare = math.max(math.exp(-9 * math.abs(t - LET_GO)), 0.6 * clamp01((t - LET_GO) / 0.4))
		CutStorm.draw(line, cuts, t - GO, 3, 1, flare, clamp01((t - BLOW) / 0.25), detail, true)
		if t > BACKED and t < BLOW then
			-- Lines pointing in at you from all round, redrawn a few times a second.
			local near = Ink.smooth((t - BACKED - 0.1) / 0.3) * (1 - Ink.smooth((t - OUT) / 0.15))
			local drawn = math.floor(t * 10)
			for i = 1, focusLines do
				local a = (i + 0.8 * Ink.hash(i, drawn)) / focusLines * 2 * math.pi
				local from = (if low then 6.5 else 4) + 2.5 * Ink.hash(i, drawn + 0.5) + 14 * (1 - near)
				local c, s = math.cos(a) * 1.35, math.sin(a)
				if s > -0.15 then -- none under the road
					local wide = near * (1.1 + 1.6 * Ink.hash(i, drawn + 0.25))
					spike(PARKED + c * from, R + 1 + s * from, PARKED + c * (from + 30), R + 1 + s * (from + 30), -4, wide, near, true)
				end
			end
			-- One glint runs off you, and the camera lets go.
			local g = math.sin(math.pi * clamp01((t - OUT + 0.4) / 0.45))
			local gx, gy = PARKED + 2, R + 0.9
			for i = 0, 3 do
				local a = 0.14 + i * math.pi / 2
				local long = (if i % 2 == 0 then 6.5 else 2.8) * g
				spike(gx + math.cos(a) * long, gy + math.sin(a) * long, gx, gy, 4, 0.42 * g, if g > 0.01 then 1 else 0, false)
			end
		end

		-- The gate: whole, then sliding apart in slices, then everywhere.
		local slide = Ink.smooth((t - LET_GO) / (BLOW - LET_GO))
		for _, c in chunks do
			if t >= BLOW then
				c.vel -= Vector3.new(0, 42 * dt, 0)
				c.cf = (c.cf + c.vel * dt) * CFrame.Angles(c.spin.X * dt, c.spin.Y * dt, c.spin.Z * dt)
				c.piece.part.CFrame = c.cf
				WinKit.fadeGate(c.piece, clamp01((t - BLOW - 0.5) / 1.1))
			elseif t >= LET_GO then
				local at = gateAt * c.piece.rel + c.slide * slide
				c.piece.part.CFrame = at
				c.cf = at
			end
		end
		local seen = still * 0.75
		for _, s in shards do
			if t >= BLOW then
				local age = t - BLOW
				s.vel *= math.exp(-1.2 * dt)
				s.vel -= Vector3.new(0, 26 * dt, 0)
				s.cf = (s.cf + s.vel * dt) * CFrame.Angles(s.spin.X * dt, s.spin.Y * dt, s.spin.Z * dt)
				s.part.CFrame = s.cf * CFrame.Angles(0, math.pi / 2, 0)
				seen = 0.75 * (1 - clamp01(age / 1.5))
			elseif t < GO + 0.3 then
				seen = 0
			end
			s.part.Transparency = 1 - seen
		end

		if t >= BLOW then
			local age = t - BLOW
			if not blown then
				blown = true
				WinKit.shake(fx, 0.6)
				WinKit.spray(streaks, mx, my, t, if detail then 64 else 30, 85, 0, 2 * math.pi, 1.3, 22)
				BikeView.popPerfect(bike, 3)
				if not fx.wonAt then
					WinKit.showWon(fx)
				end
			end
			WinKit.impactFrame(fx, t, BLOW)
			-- The blast: fire, rays, a ring, and a wave along the road past you.
			local rings = if detail then 56 else 28
			local w = 1 - math.exp(-4 * age)
			fireball(age)
			Ink.rays(line, mx, my, -3, 70, age / 0.8, if detail then 38 else 18, 0.9, BLAST_TINTS)
			Ink.ring(line, mx, my, 2, 44 * w, 44 * w, 0, 2.2 * (1 - w) + 0.08, 0.9 * (1 - w), "hot", rings)
			Ink.sliver(line, mx - 62 * w, 0.2, mx + 62 * w, 0.2, 2.4, 2 * (1 - w), 1 - w, "hot", 16)
			-- Embers keep drifting up from where it stood.
			for i = 1, if detail then 26 else 12 do
				local u = (t * (0.22 + 0.2 * Ink.hash(i, 21)) + Ink.hash(i, 22)) % 1
				local x = mx + (Ink.hash(i, 23) - 0.5) * 22 + 1.5 * math.sin(t * 1.3 + i) + 5 * u
				local y = 0.4 + 15 * u
				local shown = Ink.smooth((age - 0.4) / 0.6) * math.sin(math.pi * u)
				Ink.sliver(line, x, y, x + 0.25, y + 0.9, 1, 0.26, shown, if i % 3 == 0 then "hot" else "warm", 2)
			end
		end
		WinKit.drawStreaks(line, streaks, t, dt)
		brush.finish()
		for i = spikesUsed + 1, #spikes do
			spikes[i].Transparency = 1
		end

		-- A push in as you wind up, out for the storm, right up to you as you wait with your
		-- back to the gate, and out again before it all blows.
		local windUp = if t < GO then Ink.smooth(t / GO) else 0
		local close = Ink.smooth((t - BACKED - 0.05) / 0.35) * (1 - Ink.smooth((t - OUT) / 0.22))
		local after = Ink.smooth((t - BACKED) / 0.8)
		local wide = Vector3.new(ctx.x + mx - 4 + 10 * after, ground + (if low then 27 else 9), 0)
		local pushed = wide:Lerp(Vector3.new(ctx.x - BACK + 6, ground + (if low then 0 else 5), 0), windUp)
		-- On a level finish WinFx keeps the ground low on screen, clear of the numbers.
		fx.focus = pushed:Lerp(Vector3.new(ctx.x + PARKED, ground + (if low then 0 else R + 1), 0), close)
		local far = (if low then 80 else 78) - 34 * windUp
		-- It keeps creeping in while nothing happens.
		fx.distance = far + ((if low then CLOSE_LOW else CLOSE) * (1.08 - 0.16 * clamp01((t - BACKED) / HOLD)) - far) * close
	end
end

return WinCuts
