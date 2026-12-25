--!strict
-- The Naughty List win animation (Christmas only). Snow is falling on a quiet road. Then the
-- ground cracks, chains lash up out of it and round your ride, and it can't get away. The road
-- tears open and Krampus (shared/KrampusGiant) climbs out, holds you up in front of his face
-- and roars. A breath of silence... and he drags you down with him, through the rock, to a
-- slab over a lake of lava (shared/HellPit). He comes up behind it, takes hold of it with both
-- hands and roars in your face. That's where you stay until you ride on.
-- Everything is measured from where you finished: (0, 0) is the ground there.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Brush = require("./Brush")
local Config = require(ReplicatedStorage.Shared.Config)
local Graphics = require("./Graphics")
local HellPit = require(ReplicatedStorage.Shared.HellPit)
local Ink = require(ReplicatedStorage.Shared.Ink)
local KrampusGiant = require(ReplicatedStorage.Shared.KrampusGiant)
local Paint = require(ReplicatedStorage.Shared.Paint)
local Shake = require(ReplicatedStorage.Shared.Shake)
local WinKit = require("./WinKit")

local WinNaughty = {}

local R = Config.Bike.wheelRadius
local clamp01, smooth = WinKit.clamp01, Ink.smooth
local rng = WinKit.rng

local CRACK = 0.55 -- the road splits
local LASHES = { 0.95, 1.13, 1.28 } -- a chain gets you
local STRAIN = 1.45 -- you try to ride off
local OPEN = 2.05 -- the road tears open
local RISE = 2.25 -- he climbs out
local ROAR = 3.15
local HUSH = 3.85 -- everything goes still
local YANK = 4.15 -- down you go
local FALL = 1.3
local LAND = YANK + FALL
local EMERGE = LAND + 0.45 -- he comes up behind the slab
local GRAB = EMERGE + 0.4 -- both hands on it
local ROAR2 = GRAB + 0.35
local BELLOW = 1.5 -- how long that one lasts
local LOW = 27 -- on a level finish: this far over the road, so it all stays under the numbers
local HOT: { Ink.Tint } = { "hot", "ember", "warm" }

local function paints(): Brush.Paints
	local all: Brush.Paints = table.clone(HellPit.PAINTS)
	for tint, c in KrampusGiant.PAINTS do
		all[tint] = c
	end
	return all
end

-- The road between two points taken out: its own parts are hidden, and what is left of each
-- is drawn again. Call the result with how far either side of `x` the gap reaches now.
local function cutRoad(fx: WinKit.Show, x: number, ground: number, most: number): (number) -> ()
	type End = { part: BasePart, from: CFrame, a: number, b: number, size: Vector3, side: number }
	local ends: { End } = {}
	local level = workspace:FindFirstChild("Level")
	if level then
		for _, d in level:GetDescendants() do
			if not d:IsA("BasePart") then
				continue
			end
			local part = d :: BasePart
			local name = part.Name
			if not (string.find(name, "^Crest%d") or string.find(name, "^Track%d") or string.find(name, "^Bed%d")) then
				continue
			end
			local cf, size = part.CFrame, part.Size
			local along = cf.RightVector.X
			if along < 0.5 or math.abs(cf.Position.Y - ground) > 25 then
				continue
			end
			-- Where the gap can reach, in studs along the part from its middle.
			local a, b = -size.X / 2, size.X / 2
			local gapA, gapB = (x - most - cf.Position.X) / along, (x + most - cf.Position.X) / along
			if gapB <= a or gapA >= b then
				continue
			end
			for side = -1, 1, 2 do
				local copy = part:Clone() :: BasePart
				copy.Parent = fx.folder
				table.insert(ends, { part = copy, from = cf, a = a, b = b, size = size, side = side })
			end
			part.LocalTransparencyModifier = 1
			table.insert(fx.hiddenFinish, part)
		end
	end
	return function(reach: number)
		for _, e in ends do
			local along = e.from.RightVector.X
			local edge = (x + e.side * reach - e.from.Position.X) / along
			local a = if e.side < 0 then e.a else math.max(e.a, edge)
			local b = if e.side < 0 then math.min(e.b, edge) else e.b
			local long = b - a
			e.part.Transparency = if long > 0.02 then 0 else 1
			if long > 0.02 then
				e.part.Size = Vector3.new(long, e.size.Y, e.size.Z)
				e.part.CFrame = e.from * CFrame.new((a + b) / 2, 0, 0)
			end
		end
	end
end

function WinNaughty.play(fx: WinKit.Show, ctx: WinKit.Context): WinKit.Step
	local bike = fx.bike
	local ground = WinKit.groundAt(ctx.level, ctx.x, ctx.y - R)
	local detail = not Graphics.isLow()
	local low = ctx.underHud == true
	local k = if low then 0.52 else 1.05
	local big = if low then 0.62 else 1.4 -- his size down below
	local grown = if low then 1.15 else 1.5 -- and yours
	local pit = HellPit.new(k, if low then 100 else 165)
	local floor = -pit.depth
	-- The cavern and the slab are built to his size down there.
	local den = HellPit.new(big, pit.depth)

	local veil = WinKit.newVeil(fx, ctx)
	local rock = Instance.new("Folder")
	rock.Name = "Pit"
	rock.Parent = fx.folder
	local scenery = Brush.new(rock, paints())
	scenery.start(ctx.x, ground)
	HellPit.still(scenery.pen, { k = big, half = pit.half, depth = pit.depth }, detail)
	scenery.finish()
	local stones = rock:GetChildren() :: { BasePart }
	local bare = -1 -- how much of the rock is still to fade in
	local brush = Brush.new(fx.folder, paints())
	local pen, line = brush.pen, brush.line
	local setGap = cutRoad(fx, ctx.x, ground, pit.half)
	setGap(0)

	-- The gate goes down the hole too.
	type Loose = { part: BasePart, piece: WinKit.GatePiece, cf: CFrame, vel: Vector3, spin: number, at: number? }
	local loose: { Loose } = {}
	local gate, gateAt = WinKit.takeGate(fx, ctx)
	local lights: { WinKit.GatePiece } = {}
	for _, g in WinKit.cutGate(fx, gate) do
		if WinKit.isLight(g) then
			table.insert(lights, g)
		else
			local cf = gateAt * g.rel
			g.part.CFrame = cf
			table.insert(loose, { part = g.part, piece = g, cf = cf, vel = Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(-6, 8), 0), spin = rng:NextNumber(-3, 3) })
		end
	end
	local streaks: { WinKit.Streak } = {}
	local lean = math.atan2(math.sin(ctx.angle), math.cos(ctx.angle))
	local drop = math.max(0, ctx.y - R - ground)
	local quake = Shake.new()
	local done: { [string]: boolean } = {}
	-- True the first time `t` is past `at`.
	local function once(name: string, t: number, at: number): boolean
		if t < at or done[name] then
			return false
		end
		done[name] = true
		return true
	end
	local function hit(size: number, x: number?)
		Shake.add(quake, 0.7 * size)
		Shake.kick(quake, 20 * (x or 0), -70 * size)
	end
	local camY = 0
	local camFar = 0

	-- Where the ride is, and how it leans.
	local hold = 3.4 * k -- he holds you up this high
	local function rideAt(t: number): (number, number, number)
		local settle = clamp01(t / 0.3)
		local x, y, a = 0, R + drop * (1 - settle * settle), lean * (1 - settle)
		for i, at in LASHES do -- every chain jerks it
			local d = t - at
			if d > 0 and t < RISE then
				y += math.max(0, 9 * d - 34 * d * d) * 0.6
				a += 0.22 * math.exp(-7 * d) * math.sin(22 * d) * (if i % 2 == 0 then 1 else -1)
			end
		end
		if t > STRAIN then
			local go = smooth((t - STRAIN) / 0.28) * (1 - smooth((t - OPEN + 0.05) / 0.35))
			x += (6 * k + 0.25 * math.sin(t * 55)) * go
			a += 0.16 * go -- pulling so hard that the front comes up
		end
		if t > OPEN then
			-- The ground goes; the chains hold it up.
			local lift = smooth((t - OPEN) / 0.8)
			local d = t - OPEN
			y += (hold + 0.4 * grown - R) * lift
			x += 1.3 * k * math.sin(3 * d) * math.exp(-0.7 * d)
			a += 0.3 * math.sin(3.4 * d) * math.exp(-0.6 * d) + 0.03 * math.sin(t * 50) * smooth((t - ROAR) / 0.1) * (1 - smooth((t - HUSH) / 0.1))
		end
		if t > YANK then
			local u = clamp01((t - YANK) / FALL)
			local top = y
			y = top + (floor + R * grown - top) * u ^ 1.45
			x *= 1 - u
			a += -2 * math.pi * smooth(u) + 0.25 * math.sin(9 * u) * (1 - u)
			if t > LAND then
				local d = t - LAND
				y += math.max(0, 13 * d - 50 * d * d)
				a = 0.2 * math.exp(-5 * d) * math.sin(20 * d)
				local g = t - GRAB
				if g > 0 then -- his hands come down on the slab
					y += math.max(0, 10 * g - 44 * g * g)
					a += 0.12 * math.exp(-5 * g) * math.sin(18 * g)
				end
			end
		end
		return x, y, a
	end

	return function(t, dt)
		brush.start(ctx.x, ground)
		veil.Transparency = 1 - (0.72 * smooth(t / 0.7) + 0.28 * smooth((t - OPEN) / 0.6))
		local rx, ry, ra = rideAt(t)
		local below = t >= LAND
		local shown = smooth(t / 0.45)
		if bare ~= 1 - shown then
			bare = 1 - shown
			for _, stone in stones do
				stone.LocalTransparencyModifier = bare
			end
		end
		local open = if t < OPEN then 0 else WinKit.easeOutBack(clamp01((t - OPEN) / 0.55))
		open = math.min(open, 1)
		setGap(pit.half * open)
		if t < YANK + 0.8 then
			HellPit.mouth(pen, pit, open, shown)
		end
		local roar1 = smooth((t - ROAR) / 0.12) * (1 - smooth((t - HUSH + 0.08) / 0.14))
		local d2 = t - ROAR2
		local roar2 = smooth(d2 / 0.1) * (1 - smooth((d2 - BELLOW) / 0.4))
		-- Afterwards he growls at you now and again.
		local growl = if d2 > BELLOW + 0.6 then 0.45 * smooth(2.4 * math.sin((d2 - BELLOW) * 1.15) - 1.2) else 0

		-- Snow, until he comes.
		local calm = 1 - smooth((t - RISE) / 0.4)
		if calm > 0 then
			for i = 1, if detail then 44 else 18 do
				local v = (Ink.hash(i, 1) + t * (0.1 + 0.07 * Ink.hash(i, 2))) % 1
				local x = (Ink.hash(i, 3) * 2 - 1) * 60 + 2 * math.sin(t * 1.2 + i)
				pen.dot(x, 46 * (1 - v), if i % 3 == 0 then 4 else -4, 0.3 + 0.4 * Ink.hash(i, 4), 0.75 * calm * math.min(1, 6 * v, 8 * (1 - v)), "fur")
			end
		end

		-- The crack in the road, wider with every chain
		if t > CRACK and t < OPEN + 0.3 then
			local split = 0.25 * clamp01((t - CRACK) / 0.1)
			for _, at in LASHES do
				split += 0.25 * clamp01((t - at) / 0.08)
			end
			split += 0.5 * smooth((t - STRAIN) / (OPEN - STRAIN))
			local fade = 1 - smooth((t - OPEN) / 0.3)
			for i = 1, 9 do
				local side = if i % 2 == 0 then 1 else -1
				local far = (3 + 9 * Ink.hash(i, 31)) * k * split
				Ink.sliver(line, side * 0.2, 0.1, side * far, 0.1 + 0.2 * Ink.hash(i, 32), 1.8, 0.4 * k, fade, if i % 3 == 0 then "hot" else "ember", 5, side * 0.4)
				-- ...and down into the rock, in jags
				local deep = (5 + 11 * Ink.hash(i, 33)) * k * split
				Ink.bolt(line, side * far * 0.12, 0, side * far * 0.8, -deep, 1.7, 0.5 * k * math.min(1, split), fade, if i % 3 == 0 then "ember" else "eye", 6, 0.16, i)
			end
			for i = 1, if detail then 9 else 4 do -- red light out of it
				local x = (Ink.hash(i, 35) - 0.5) * 9 * k * split
				local tall = (5 + 9 * Ink.hash(i, 36)) * k * split * (0.9 + 0.1 * math.sin(t * 11 + i))
				local wide = (0.5 + 1.1 * Ink.hash(i, 34)) * k
				pen.tri(x - wide, 0, x + wide, 0, x * 1.6, tall * 1.3, -1.8 - 0.01 * i, 0.16 * fade, "eye")
			end
			quake.trauma = math.max(quake.trauma, 0.22 + 0.25 * split)
		end
		if once("crack", t, CRACK) then
			hit(0.5)
			WinKit.spray(streaks, 0, 0.2, t, 14, 34 * k, 0.5, math.pi - 0.5, 0.6, 60, { "hot", "ember", "eye" })
		end

		-- Krampus: where he is, and what his hands are doing
		local kx, ky, ks = 0, -60 * k, k
		local lx, ly, la = -8 * k, -40 * k, 1.4
		local grip, eyes, bow, tip = 1, 1, 0, 0
		local reachZ = 2.1
		if t >= RISE and t < LAND + 0.3 then
			local up = clamp01((t - RISE) / 0.75)
			ky = -38 * k + 45.5 * k * WinKit.easeOutBack(up)
			-- Hands first, up over the edge, then higher with you between them
			local lift = smooth((t - RISE + 0.12) / 0.6)
			lx, ly = -(9 + 2.2 * lift) * k, (-26 + 36 * lift) * k
			bow = 0.25 + 0.75 * smooth((t - ROAR + 0.3) / 0.35) - 0.45 * smooth((t - HUSH) / 0.2)
			eyes = 0.8 + 0.55 * roar1 + 0.3 * smooth((t - HUSH) / 0.1)
			tip = 0.05 * math.sin(t * 2) + 0.05 * roar1 * math.sin(t * 31)
			-- He gathers himself, and goes.
			local ready = smooth((t - HUSH) / 0.22)
			ly += 2.6 * k * ready
			ky += 1 * k * ready
			if t > YANK then
				local v = t - YANK
				local u = clamp01(v / 0.3)
				-- He is under you from here, hauling.
				ky = ky + (ry - 17 * k - ky) * smooth(v / 0.22) - 30 * k * smooth((t - LAND + 0.35) / 0.35)
				lx, ly = lx + (-6.5 * k - lx) * u, ly + (ky + 12 * k - ly) * u
				bow = 0
				eyes = 1.45
			end
		elseif below then
			ks = big
			local up = WinKit.easeOutBack(clamp01((t - EMERGE) / 0.5))
			local settle = 0.5 * math.sin(t * 1.4)
			ky = floor + (-42 + 46.5 * up + settle * clamp01((t - GRAB) / 1)) * big
			grip = 0.25
			-- Up over the slab, then down on its ends
			local over = smooth((t - EMERGE - 0.1) / 0.2)
			reachZ = if over < 0.6 then -3.1 else 2.4 -- out of the lake, not in front of it
			local slam = clamp01((t - EMERGE - 0.24) / (GRAB - EMERGE - 0.24)) ^ 2
			lx = (-15 + 3.6 * slam) * big
			ly = floor + (-30 + 40 * over - 8.6 * slam) * big
			la = 1.2 - 2.75 * slam
			bow = 0.35 + 0.65 * smooth((d2 + 0.3) / 0.3) - 0.5 * smooth((d2 - BELLOW) / 0.6) + 0.4 * growl
			eyes = 0.95 + 0.5 * roar2 + 0.4 * growl
			tip = 0.06 * math.sin(t * 1.1) * clamp01(d2) + 0.04 * roar2 * math.sin(t * 29)
		end
		if t >= RISE - 0.05 and (not below or t > EMERGE - 0.05) then
			local ra2 = math.pi - la
			KrampusGiant.draw(pen, {
				x = kx,
				y = ky,
				k = ks,
				z = -4.2,
				handZ = reachZ,
				hands = { { x = lx, y = ly, a = la }, { x = -lx, y = ly, a = ra2 } },
				grip = grip,
				roar = math.max(roar1, roar2, growl),
				eyes = eyes,
				lean = tip,
				bow = bow,
				alpha = 1,
			}, t, detail)
		end

		-- The chains: out of the crack, then from his fists, round the ride
		if t < LAND then
			for i, at in LASHES do
				local out = clamp01((t - at + 0.14) / 0.14)
				if out <= 0 then
					continue
				end
				local side = if i % 2 == 0 then 1 else -1
				local hand = if i == 3 then 0 else smooth((t - RISE - 0.1) / 0.3)
				local ax, ay = side * 2.2 * k * (i - 1) / 2, -7 * k
				local slack = (1 - out) * 5 * k + (if t < STRAIN then 1.1 * k * math.exp(-6 * (t - at)) else 0)
				if hand > 0 then
					ax, ay = ax + (side * lx * -1 - ax) * hand, ay + (ly + 0.6 * k - ay) * hand
				elseif i == 3 then
					ay -= 22 * k * smooth((t - RISE) / 0.5)
				end
				-- It shoots up past you and comes down round you.
				local tx, ty = rx + (1 - out) * side * 5, ry + 6 * k * math.sin(math.pi * out) * (1 - out)
				if i == 3 and t > OPEN then
					local gone = smooth((t - OPEN) / 0.3)
					ay -= 30 * k * gone
					if gone >= 1 then
						continue
					end
				end
				Paint.chain(pen, ax, ay, ax + (tx - ax) * out, ay + (ty - ay) * out, -slack, 1.25 * math.max(k, 0.7), 2.2, 1, detail)
			end
		end
		if t > LASHES[1] then
			-- Wound round it, crossing
			local c, s = math.cos(ra), math.sin(ra)
			local size = 1 + (grown - 1) * smooth((t - OPEN) / 0.8)
			for i, at in LASHES do
				if t >= at then
					local x0 = ({ -1.2, 0.9, -0.2 })[i] * size
					local x1 = ({ -0.1, -0.5, 1.2 })[i] * size
					local y0, y1 = -0.75 * size, 1.05 * size
					Paint.chain(pen, rx + x0 * c - y0 * s, ry + x0 * s + y0 * c, rx + x1 * c - y1 * s, ry + x1 * s + y1 * c, 0, 0.62 * size, 2.05, 1, detail)
				end
			end
			if below then -- broken ends, trailing off the slab
				for side = -1, 1, 2 do
					local x1 = side * 9.4 * big
					Paint.chain(pen, rx + side * size, ry - 0.2, x1, floor + 0.35, 0.9 * big, 0.8 * size, 2.05, 1, detail)
				end
			end
		end
		for i, at in LASHES do
			if once("lash" .. i, t, at) then
				hit(0.5 + 0.12 * i, if i % 2 == 0 then 1 else -1)
				BikeView.sink(bike, 10)
				WinKit.spray(streaks, rx, ry, t, if detail then 14 else 6, 30, 0, 2 * math.pi, 0.4, 30, { "hot", "warm" })
			end
		end
		if t > STRAIN and t < OPEN and detail then -- wheels spinning, getting nowhere
			WinKit.spray(streaks, rx - 1.4, 0.2, t, 1, 34, 2.5, 3.0, 0.5, 40, HOT)
		end

		-- The road goes.
		if once("open", t, OPEN) then
			hit(1.1)
			WinKit.spray(streaks, 0, 0, t, if detail then 46 else 18, 70 * math.sqrt(k), 0.4, math.pi - 0.4, 1, 50, { "hot", "ember", "eye" })
		end
		if t > OPEN and t < YANK + 0.4 then
			for i = 1, if detail then 12 else 5 do -- heat rising out of the pit
				local x = (i / 13 * 2 - 1) * pit.half * 0.95
				local tall = (12 + 16 * Ink.hash(i, 37)) * k * open * (0.8 + 0.2 * math.sin(t * 5 + i))
				local wide = (1 + 1.6 * Ink.hash(i, 38)) * k
				pen.tri(x - wide, -44 * k, x + wide, -44 * k, x * 1.12, tall, -5.2 - 0.02 * i, 0.16, if i % 2 == 0 then "eye" else "ember")
			end
		end
		for _, g in lights do
			WinKit.fadeGate(g, clamp01(t / 0.5))
		end
		for _, s in loose do
			local off = math.abs(s.cf.Position.X - ctx.x)
			if not s.at and t > OPEN and (off < pit.half * open or open >= 1) then
				s.at = t
			end
			local at = s.at
			if at then
				s.vel -= Vector3.new(0, 95 * dt, 0)
				s.cf = (s.cf + s.vel * dt) * CFrame.Angles(0, 0, s.spin * dt)
				s.part.CFrame = s.cf
				WinKit.fadeGate(s.piece, clamp01((t - at - 0.5) / 0.5))
			elseif t > CRACK then
				local rattle = 0.15 * quake.trauma
				s.part.CFrame = s.cf * CFrame.new(rattle * math.sin(t * 71 + off), rattle * math.sin(t * 83 + off), 0)
			end
		end
		if once("shoulders", t, RISE + 0.3) then
			hit(0.9)
			WinKit.spray(streaks, 0, 0, t, if detail then 26 else 10, 56 * math.sqrt(k), 0.2, math.pi - 0.2, 0.9, 50, { "ember", "eye", "hot" })
		end
		if once("roar", t, ROAR) then
			hit(1)
		end
		if roar1 > 0 then
			quake.trauma = math.max(quake.trauma, 0.62 * roar1)
			local fx0, fy0 = KrampusGiant.face({ x = kx, y = ky, k = ks, bow = bow } :: any)
			Ink.rays(line, fx0, fy0 - 2 * ks, -5.4, 60 * k, clamp01((t - ROAR) / 0.7), if detail then 28 else 12, 0.9 * k, { "ember", "eye" })
		elseif t > HUSH and t < YANK then
			quake.trauma *= math.exp(-22 * dt)
		end

		-- The fall: rock and sparks flying up past you
		if once("yank", t, YANK) then
			hit(1.3)
		end
		if t > YANK and t < LAND then
			local fast = clamp01((t - YANK) / 0.35)
			for i = 1, if detail then 34 else 14 do
				local v = (t * (2.2 + 1.5 * Ink.hash(i, 51)) + Ink.hash(i, 52)) % 1
				local x = (Ink.hash(i, 53) * 2 - 1) * pit.half * 0.96
				local y = ry - 42 * k + 90 * k * v
				local long = (5 + 9 * Ink.hash(i, 54)) * k * fast
				Ink.sliver(line, x, y - long, x, y + long, if i % 3 == 0 then 3 else -5, (0.16 + 0.3 * Ink.hash(i, 55)) * k, 0.8 * fast, if i % 3 == 0 then "hot" elseif i % 3 == 1 then "ember" else "eye", 4)
			end
			quake.trauma = math.max(quake.trauma, 0.45 * fast)
		end

		-- Down there
		if t > YANK + 0.35 then
			local dip = 0
			local tilt = 0
			if below then
				local v = t - LAND
				dip = -1.6 * big * math.exp(-4 * v) * math.sin(15 * v)
				tilt = 0.02 * math.sin(t * 1.3)
				if t > GRAB then
					dip -= 1.2 * big * math.exp(-4 * (t - GRAB)) * math.sin(15 * (t - GRAB))
				end
			end
			HellPit.slab(pen, den, dip, tilt * 0.3, t, detail)
			HellPit.alive(pen, den, t, roar2, detail)
			if below then
				ry += dip * 0.6
			end
		end
		local lake = -HellPit.lake(den)
		if once("land", t, LAND) then
			hit(1.4)
			BikeView.sink(bike, 16)
			WinKit.spray(streaks, 0, floor + 0.4, t, if detail then 24 else 10, 60 * big, 0.05, 0.5, 0.7, 40, HOT)
			WinKit.spray(streaks, 0, floor + 0.4, t, if detail then 24 else 10, 60 * big, math.pi - 0.5, math.pi - 0.05, 0.7, 40, HOT)
		end
		if once("emerge", t, EMERGE + 0.08) then
			hit(0.8)
			for side = -1, 1, 2 do
				WinKit.spray(streaks, side * 9 * big, lake, t, if detail then 26 else 10, 74 * math.sqrt(big), 1.0, 2.1, 1.1, 60, HOT)
			end
		end
		if once("grab", t, GRAB) then
			hit(1.2)
			BikeView.sink(bike, 14)
			for side = -1, 1, 2 do
				WinKit.spray(streaks, side * 11.4 * big, floor, t, if detail then 14 else 6, 36, 0.2, math.pi - 0.2, 0.6, 50, HOT)
			end
		end
		if once("roar2", t, ROAR2) then
			Shake.add(quake, 1)
			Shake.kick(quake, 0, 80)
			if not fx.wonAt then
				WinKit.showWon(fx)
			end
		end
		if d2 > 0 then
			quake.trauma = math.max(quake.trauma, 0.6 * roar2, 0.3 * growl)
			local fx0, fy0 = KrampusGiant.face({ x = kx, y = ky, k = ks, bow = bow } :: any)
			Ink.rays(line, fx0, fy0 - 2 * ks, -5.4, 74 * big, d2 / 0.9, if detail then 32 else 14, 1.1 * big, { "hot", "ember", "warm" })
			-- The lake erupts either side of him, and does it again whenever he growls.
			local burst = math.max(roar2, growl)
			if burst > 0.05 then
				for i = 1, if detail then 26 else 10 do
					local side = if i % 2 == 0 then 1 else -1
					local v = (t * (0.9 + 0.5 * Ink.hash(i, 61)) + Ink.hash(i, 62)) % 1
					local x0 = side * (25 + 3 * (Ink.hash(i, 63) - 0.5)) * big
					local high = (20 + 12 * Ink.hash(i, 64)) * big * burst
					local out = (Ink.hash(i, 65) - 0.5) * 16 * big
					local function jet(u: number): (number, number)
						return x0 + out * u, lake + 4 * high * u * (1 - u)
					end
					local ax, ay = jet(math.max(0, v - 0.09))
					local bx, by = jet(v)
					local wide = (1.1 - 0.6 * v) * big
					local gone = burst * (1 - v ^ 4)
					local tint: Ink.Tint = if i % 3 == 0 then "hot" elseif i % 3 == 1 then "heat7" else "heat8"
					local dx, dy = bx - ax, by - ay
					local long = math.max(math.sqrt(dx * dx + dy * dy), 1e-3)
					local nx, ny = -dy / long * wide / 2, dx / long * wide / 2
					pen.tri(bx + nx, by + ny, bx - nx, by - ny, ax - dx, ay - dy, -3 + 0.02 * i, gone, tint)
					pen.dot(bx, by, -3 + 0.02 * i, wide, gone, tint)
				end
			end
		end
		WinKit.impactFrame(fx, t, ROAR2)

		BikeView.setScale(bike, 1 + (grown - 1) * smooth((t - OPEN) / 0.8))
		BikeView.update(bike, ctx.x + rx, ground + ry, ra, if t > STRAIN and t < OPEN then 99 else 0, false, dt)
		WinKit.drawStreaks(line, streaks, t, dt)
		brush.finish()

		-- The camera is placed by hand all the way, because it has to follow you down.
		local jx, jy, turn = Shake.step(quake, dt)
		local px, py = Shake.stepKick(quake, dt)
		local size = if low then 1 else 1.5
		local wantY, wantFar
		if low then
			wantY = LOW * WinKit.LEVEL_ZOOM + (if t > YANK then math.min(0, ry - hold) else 0)
			wantY = math.max(wantY, floor + LOW * WinKit.LEVEL_ZOOM)
			wantFar = 86 * WinKit.LEVEL_ZOOM
		elseif t < YANK then
			-- Creep in; back off as he comes out; in on his face for the roar.
			local creep = smooth((t - 0.2) / 1.8)
			local back = smooth((t - OPEN) / 0.6)
			local close = smooth((t - ROAR + 0.25) / 0.45)
			wantY = 7 - 3 * creep + 9 * back + 1.5 * close
			wantFar = 78 - 24 * creep + 32 * back - 26 * close
		else
			local down = clamp01((t - YANK) / 0.3)
			local settle = smooth((t - LAND + 0.25) / 0.5)
			local close = smooth((d2 + 0.2) / 0.35) * (1 - smooth((d2 - BELLOW) / 1.2))
			wantY = ry - 5 * down * (1 - settle) + 21 * settle - 2.5 * close
			wantFar = 80 - 14 * down * (1 - settle) + 4 * settle - 14 * close
		end
		if camFar == 0 then
			camY, camFar = wantY, wantFar
		end
		-- It hangs back for a blink when you're pulled away, then catches up.
		local follow = if t > YANK and t < LAND then 6 + 16 * clamp01((t - YANK) / 0.45) else 8
		camY += (wantY - camY) * (1 - math.exp(-follow * dt))
		camFar += (wantFar - camFar) * (1 - math.exp(-6 * dt))
		local focus = Vector3.new(ctx.x + (if low then 0 else rx * 0.3) + (jx + px) * size, ground + camY + (jy + py) * size, 0)
		fx.view = CFrame.lookAt(focus + Vector3.new(0, 2, camFar), focus) * CFrame.Angles(0, 0, turn)
	end
end

return WinNaughty
