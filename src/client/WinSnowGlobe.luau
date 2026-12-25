--!strict
-- The Snow Globe win animation (Christmas only). Night falls, it starts to snow, and a
-- Christmas tree shoots up out of the road tier by tier. You ride up it, round and round,
-- hanging the lights as you go, and backflip over the top; the star lights up under you and
-- everything with it. You land by the tree, presents hop out of the snow, a snowman waves...
-- and the view draws back until it is all inside a snow globe on a table, which gets a shake.
-- The scenery is shared/SnowGlobe, measured from the foot of the tree.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeView = require("./BikeView")
local Brush = require("./Brush")
local Config = require(ReplicatedStorage.Shared.Config)
local Graphics = require("./Graphics")
local Ink = require(ReplicatedStorage.Shared.Ink)
local Shake = require(ReplicatedStorage.Shared.Shake)
local SnowGlobe = require(ReplicatedStorage.Shared.SnowGlobe)
local WinKit = require("./WinKit")

local WinSnowGlobe = {}

local R = Config.Bike.wheelRadius
local clamp01, smooth = WinKit.clamp01, Ink.smooth
local rng = WinKit.rng

local GROW, GROWN = 0.45, 1.65 -- the tree comes up
local GO = 1.35 -- you set off for it
local UP = 1.75 -- and start climbing
local TOP = 3.75
local LIT = 4.25 -- the star
local DOWN = 5.05 -- you're back on the ground
local CLOSE = 5.35 -- the view draws back
local SET = 6.15 -- the globe lands on its stand
local AWAY = 15 -- units from you to the tree
local FLATTER = 0.42 -- going round the tree takes you this much less towards and away from you
local LOW = 27 -- on a level finish: this far over the road, so it all stays under the numbers
local GLITTER: { Ink.Tint } = { "gold", "hot", "warm" }
local POWDER: { Ink.Tint } = { "snow", "glass" }

function WinSnowGlobe.play(fx: WinKit.Show, ctx: WinKit.Context): WinKit.Step
	local bike = fx.bike
	local ground = WinKit.groundAt(ctx.level, ctx.x, ctx.y - R)
	local detail = not Graphics.isLow()
	local low = ctx.underHud == true
	local k = if low then 0.52 else 1
	local size = if low then 0.85 else 1.1 -- yours
	local wide = math.max(62, 125 / k) -- how far the land goes: past the edges of the screen
	local tx = ctx.x + AWAY * k

	local function brushIn(name: string): (Brush.Brush, Folder)
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = fx.folder
		local b = Brush.new(folder, SnowGlobe.PAINTS)
		b.start(tx, ground)
		return b, folder
	end
	-- What stands still is drawn once, or only while it's changing.
	local far, farFolder = brushIn("Night")
	SnowGlobe.still(far.pen, k, wide, detail)
	far.finish()
	local farParts = farFolder:GetChildren() :: { BasePart }
	local hidden = -1
	local sky = brushIn("Sky")
	local skyAt = -1
	local snowfield = brushIn("Snowfield")
	local frame = brushIn("Globe")
	local deepWas, closeWas, setWas = -1, -1, -1
	local brush = brushIn("Tree")
	local pen, line = brush.pen, brush.line

	local gate, gateAt = WinKit.takeGate(fx, ctx)
	local lean = math.atan2(math.sin(ctx.angle), math.cos(ctx.angle))
	local drop = math.max(0, ctx.y - R - ground)
	local streaks: { WinKit.Streak } = {}
	local quake = Shake.new()
	local spin = 0
	local done: { [string]: boolean } = {}
	-- True the first time `t` is past `at`.
	local function once(name: string, t: number, at: number): boolean
		if t < at or done[name] then
			return false
		end
		done[name] = true
		return true
	end
	-- The ride is moved nearer and further and turned round.
	fx.undo = function()
		bike.back = 0
		bike.turn = 0
	end
	if not low then
		fx.won.Position = UDim2.fromScale(0.5, 0.11) -- over the globe
	end

	-- Where the ride is from the foot of the tree: across, up, nearer; which way it faces and
	-- how it leans.
	local wheels = R * size + 0.6 * k -- on the snow
	local function rideAt(t: number): (number, number, number, number, number)
		if t < UP then
			local settle = clamp01(t / 0.3)
			local go = clamp01((t - GO) / (UP - GO))
			local sx, sy = SnowGlobe.climb(0)
			local x = -AWAY * k + (AWAY + sx) * k * go * go
			local y = R + drop * (1 - settle * settle) + (wheels - R + sy * k * go ^ 3) * smooth(t / 1.2)
			-- Rolls back onto the back wheel, then goes.
			local rear = 0.3 * smooth((t - GO + 0.25) / 0.25) * (1 - go)
			return x, y + 1.3 * math.sin(rear) * size, 0, -math.pi / 2 * smooth(go), lean * (1 - settle) + rear + 0.16 * go
		elseif t < TOP then
			-- Faster and faster
			local v = (t - UP) / (TOP - UP)
			local u = 0.55 * v + 0.45 * v * v
			local x, y, z, turn = SnowGlobe.climb(u)
			return x * k, y * k + wheels, z * k * FLATTER, turn, 0.18
		end
		-- Off the top, backwards over the star and down on the left
		local x0, y0, _, turn0 = SnowGlobe.climb(1)
		local x1 = -13.4
		local peak = SnowGlobe.TOP + 5.5
		if t < LIT then
			local u = (t - TOP) / (LIT - TOP)
			local ease = 1 - (1 - u) ^ 2
			return (x0 * (1 - u)) * k, (y0 + (peak - y0) * ease) * k + wheels, 0, turn0 - math.pi / 2 * smooth(u), 0.18 + 1.6 * math.pi * u
		elseif t < DOWN then
			local u = (t - LIT) / (DOWN - LIT)
			return x1 * u * k, peak * (1 - u * u) * k + wheels, 2 * u, 0, 0.18 + 1.6 * math.pi + (0.4 * math.pi - 0.18) * u
		end
		local d = t - DOWN
		local bounce = 1.6 * math.exp(-4 * d) * math.abs(math.sin(9 * d))
		return x1 * k, wheels + bounce * k, 2, 0, 0.16 * math.exp(-5 * d) * math.sin(14 * d)
	end

	return function(t, dt)
		brush.start(tx, ground)
		-- Night falls.
		local night = smooth(t / 0.7)
		if hidden ~= 1 - night then
			hidden = 1 - night
			for _, p in farParts do
				p.LocalTransparencyModifier = hidden
			end
		end
		for _, g in gate do
			WinKit.fadeGate(g, smooth((t - 0.15) / 0.45))
		end
		if t > 0.15 and t < 0.6 and detail then -- it goes in a glitter
			for _ = 1, 2 do
				local g = gate[rng:NextInteger(1, #gate)]
				local at = (gateAt * g.rel).Position
				WinKit.spray(streaks, at.X - tx, at.Y - ground, t, 1, 14, 0, 2 * math.pi, 0.8, 8, GLITTER)
			end
		end

		local deep = smooth((t - 0.1) / 1.1)
		if deep ~= deepWas then
			deepWas = deep
			snowfield.start(tx, ground)
			SnowGlobe.ground(snowfield.pen, k, wide, deep)
			snowfield.finish()
		end
		local lit = if t < LIT then 0 else clamp01((t - LIT) / 0.35)
		-- The northern lights drift slowly, so 20 times a second is plenty.
		if t - skyAt >= 1 / 20 then
			skyAt = t
			sky.start(tx, ground)
			SnowGlobe.sky(sky.pen, k, wide, t, 0.35 * night + 0.65 * lit, detail)
			sky.finish()
		end
		local x, y, z, turn, roll = rideAt(t)
		local v = clamp01((t - UP) / (TOP - UP))
		local strung = 0.55 * v + 0.45 * v * v
		SnowGlobe.tree(pen, k, clamp01((t - GROW) / (GROWN - GROW)), strung, lit, t, detail)
		SnowGlobe.presents(pen, k, (t - LIT - 0.25) / 1, t, detail)
		SnowGlobe.snowman(pen, k, clamp01((t - LIT - 0.55) / 0.45), t)

		-- A puff of snow and a thump as each tier comes up
		for i = 1, 5 do
			local at = GROW + (0.12 + 0.15 * (i - 1)) * (GROWN - GROW)
			if once("tier" .. i, t, at) then
				Shake.add(quake, 0.2)
				Shake.kick(quake, 0, 16)
				WinKit.spray(streaks, 0, (2 + 4 * (i - 1)) * k, t, if detail then 12 else 5, 34 * k, -0.3, math.pi + 0.3, 0.7, 26, POWDER)
			end
		end
		-- Glitter off the back of you all the way up
		if t > UP and t < DOWN then
			local n = if detail then 2 else 1
			WinKit.spray(streaks, x, y, t, n, 9, 0, 2 * math.pi, 0.9, 9, GLITTER)
		end

		-- The star
		if once("lit", t, LIT) then
			Shake.add(quake, 0.6)
			Shake.kick(quake, 0, 50)
			BikeView.popPerfect(bike, 2)
			WinKit.spray(streaks, 0, SnowGlobe.TOP * k, t, if detail then 60 else 22, 62 * math.sqrt(k), 0, 2 * math.pi, 1.5, 16, { "gold", "hot", "warm", "red", "green" })
		end
		if t > LIT then
			local d = t - LIT
			Ink.rays(line, 0, SnowGlobe.TOP * k, -3, 46 * k, d / 1.1, if detail then 34 else 14, 0.7 * k, GLITTER)
			-- A ring of light runs out from it, and down the tree.
			local out = 1 - math.exp(-2.6 * d)
			if out < 0.96 then
				Ink.ring(line, 0, SnowGlobe.TOP * k, 2, 52 * k * out, 52 * k * out, 0, 0.9 * k * (1 - out), 0.8 * (1 - out), "gold", if detail then 48 else 28)
			end
			fx.flash.BackgroundColor3 = Color3.fromRGB(255, 236, 190)
			fx.flash.BackgroundTransparency = math.min(1, 0.25 + d * 2.4)
		end
		if once("down", t, DOWN) then
			Shake.add(quake, 0.35)
			Shake.kick(quake, 0, -40)
			BikeView.sink(bike, 12)
			WinKit.spray(streaks, x, 0.5 * k, t, if detail then 30 else 12, 34 * math.sqrt(k), 0.15, math.pi - 0.15, 0.9, 34, POWDER)
		end

		-- The globe
		local close = clamp01((t - CLOSE) / (SET - CLOSE))
		local set = clamp01((t - SET + 0.22) / 0.22) ^ 2
		if close ~= closeWas or set ~= setWas then
			closeWas, setWas = close, set
			frame.start(tx, ground)
			SnowGlobe.globe(frame.pen, k, close, set, SnowGlobe.ROOM_Z, detail)
			frame.finish()
		end
		SnowGlobe.room(pen, k, smooth((t - SET) / 0.8), t, detail)
		if once("set", t, SET) then
			Shake.add(quake, 0.75)
			Shake.kick(quake, 0, -75)
			if not fx.wonAt then
				WinKit.showWon(fx)
			end
		end
		-- It gets a shake: the snow whirls round and settles again, and does so every so often.
		local since = if t < SET then -1 else (t - SET) % 9
		local whirl = if since < 0 then 0 else smooth(since / 0.25) * (1 - smooth((since - 0.9) / 2.4))
		spin += dt * (0.6 + 7 * whirl)
		if since >= 0 and since < 0.5 and t > SET + 1 then
			quake.trauma = math.max(quake.trauma, 0.45 * math.sin(math.pi * since * 2))
		end
		SnowGlobe.snow(pen, k, wide, t, night, whirl, spin, detail)

		-- A happy little hop now and again once you're home
		if t > SET + 1 then
			local hop = (t - SET - 1) % 2.6
			if hop < 0.5 then
				y += 1.5 * k * math.sin(math.pi * hop / 0.5)
				roll += 0.28 * math.sin(math.pi * hop / 0.5)
			end
		end
		bike.back = -z
		bike.turn = turn
		BikeView.setScale(bike, 1 + (size - 1) * smooth(t / 0.8))
		BikeView.update(bike, tx + x, ground + y, roll, if t > GO and t < TOP then 99 else 0, false, dt)
		WinKit.drawStreaks(line, streaks, t, dt)
		brush.finish()

		local jx, jy, roll2 = Shake.step(quake, dt)
		local px, py = Shake.stepKick(quake, dt)
		local much = if low then 0.8 else 1.3
		fx.jolt = Vector3.new((jx + px) * much, (jy + py) * much, roll2)
		-- Up the tree with you, wide for the star, then back to take in the globe.
		local over = smooth((t - 0.3) / 1.1)
		if low then
			fx.focus = Vector3.new(ctx.x + AWAY * k * over, ground + LOW, 0)
			fx.distance = 86 + 22 * smooth((t - CLOSE) / 0.6) -- back, to get the globe's foot in
		else
			local climb = smooth((t - UP) / 0.5) * (1 - smooth((t - TOP + 0.3) / 0.5))
			local back = smooth((t - CLOSE) / 0.6)
			local follow = 13 + (y * 0.75 + 3 - 13) * climb
			fx.focus = Vector3.new(ctx.x + AWAY * k * over, ground + follow + 3 * smooth((t - TOP) / 0.4) + 1 * back, 0)
			fx.distance = 80 - 24 * climb + 7 * back
			fx.quick = 5
		end
	end
end

return WinSnowGlobe
