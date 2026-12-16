--!strict
-- Bow loops, discs, diagonal movers and the new jumps (v0.28): a bow loop kills you
-- if you let go of the throttle in it, discs hold you while you hold and let you fly
-- off when you let go, and the bot gets through every new infinite section.

local BikeSim = require("../src/shared/BikeSim")
local Bot = require("./helpers/Bot")
local Infinite = require("../src/shared/Infinite")
local LevelKit = require("../src/shared/LevelKit")
local Track = require("../src/shared/Track")
local Types = require("../src/shared/Types")

print("Danger")

local function ride(level: Track.CompiledLevel, policy: (Types.BikeState) -> number, ticks: number): Types.BikeState
	local s = BikeSim.newState(level)
	for _ = 1, ticks do
		BikeSim.step(s, policy(s), level)
		if s.status ~= "running" then
			break
		end
	end
	return s
end

-- Bow loop: hold the whole way round and you come out the other side; let go inside
-- (or come in slow) and you fall off the top to your death.
do
	local function bow(runIn: number, r: number): Track.CompiledLevel
		local k = LevelKit.new(-40, 0)
		LevelKit.flat(k, runIn)
		LevelKit.bowLoop(k, r)
		LevelKit.flat(k, 200)
		return Track.compile(LevelKit.build(k, "bow", "Bow", 100))
	end
	for _, r in { 18, 21 } do
		local level = bow(150, r)
		local held = ride(level, function()
			return BikeSim.INPUT_HOLD
		end, 60 * 10)
		assert(held.status == "finished", `bow r={r}: holding should get round ({held.crashReason})`)
		local letGo = ride(level, function(s)
			return if s.loop then 0 else BikeSim.INPUT_HOLD
		end, 60 * 10)
		assert(letGo.status == "crashed", `bow r={r}: letting go inside should be fatal`)
		local slow = ride(bow(30, r), function()
			return BikeSim.INPUT_HOLD
		end, 60 * 10)
		assert(slow.status == "crashed", `bow r={r}: coming in slow should be fatal`)
	end
	print("  bow loops: hold = through, let go or slow = dead: ok")
end

-- Discs: a still disc you drop onto from just above.
do
	local function discLevel(spin: number): Track.CompiledLevel
		local k = LevelKit.new(-40, 0)
		LevelKit.flat(k, 60)
		LevelKit.pit(k, 200, 60)
		LevelKit.flat(k, 50)
		LevelKit.circle(k, -150, 10, 8, spin)
		return Track.compile(LevelKit.build(k, "disc", "Disc", 0))
	end
	local level = discLevel(0)
	local c = (level.def.circles :: { Types.CircleDef })[1]
	local function dropOn(angle: number): Types.BikeState
		local s = BikeSim.newState(level)
		s.grounded = false
		s.x, s.y = c.x - 0.5, c.y + c.r + 4
		s.vx, s.vy = 6, 0
		s.angle = angle
		s.airTicks = 10
		return s
	end
	-- Lined up with the rim: lands on it. Upside down: crashes.
	local s = dropOn(0)
	for _ = 1, 60 do
		BikeSim.step(s, 0, level)
		if s.circle or s.status ~= "running" then
			break
		end
	end
	assert(s.circle == 1 and s.status == "running", "should land on top of the disc")
	-- Holding sticks: a full lap (even round the underside) without coming off.
	local lap = 0
	local last = s.circleAngle
	for _ = 1, 60 * 6 do
		BikeSim.step(s, BikeSim.INPUT_HOLD, level)
		assert(s.circle == 1, "holding should keep the bike on the disc")
		lap += math.abs(BikeSim.wrapAngle(s.circleAngle - last))
		last = s.circleAngle
	end
	assert(lap > 2 * math.pi, "should drive all the way round while holding")
	-- Let go when it's on the side: off it flies.
	while math.abs(BikeSim.wrapAngle(s.circleAngle - math.pi / 6)) > 0.3 do
		BikeSim.step(s, BikeSim.INPUT_HOLD, level)
	end
	BikeSim.step(s, 0, level)
	assert(s.circle == nil and not s.grounded, "letting go on the side should fly off")
	local bad = dropOn(math.pi)
	for _ = 1, 60 do
		BikeSim.step(bad, 0, level)
		if bad.status ~= "running" or bad.circle then
			break
		end
	end
	assert(bad.status == "crashed", "landing upside down on a disc should crash")
	-- A clockwise disc carries a stopped bike forward over the top.
	local spun = discLevel(-1.5)
	local t = dropOn(0)
	t.vx = 0
	for _ = 1, 30 do
		BikeSim.step(t, 0, spun)
	end
	assert(t.circle == 1 and t.circleAngle < math.pi / 2 - 0.1, "a clockwise disc should carry the bike forward")
	print("  discs: land, stick while holding, fly off when let go, carry: ok")
end

-- The bot gets through every new section, mixed with plain hops.
do
	local NEW = {
		"gap jumps",
		"step up",
		"pit jump",
		"diagonal lift",
		"bow loop",
		"diagonal steps",
		"disc hop",
		"bow kick",
		"disc chain",
		"swaying discs",
		"bobbing discs",
		"big bow",
	}
	local saved = Infinite.CHUNKS
	local failed = {}
	for _, name in NEW do
		local keep = {}
		for _, c in saved do
			if c.name == name or c.name == "hop" then
				table.insert(keep, c)
			end
		end
		assert(#keep == 2, `no section called {name}`)
		Infinite.CHUNKS = keep
		for seed = 1, 3 do
			local r = Bot.solve(Track.compile((Infinite.generate(seed, 6, 0))), 3, 40)
			if r.state.status ~= "finished" then
				table.insert(failed, `{name} seed {seed}: {r.state.crashReason} at x={math.floor(r.state.x)}`)
			end
		end
	end
	Infinite.CHUNKS = saved
	assert(#failed == 0, `bot failed new sections: {table.concat(failed, ", ")}`)
	print(`  bot clears all {#NEW} new sections: ok`)
end
