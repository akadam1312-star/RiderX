--!strict
-- The background's answers (shared/Reactions): every role is known, nothing comes near the
-- track or breaks, it all ends by itself, and lights never strobe.

local HudSkins = require("../src/shared/HudSkins")
local Reactions = require("../src/shared/Reactions")
local Scenery = require("../src/shared/Scenery")

local function ok(name: string, cond: boolean)
	assert(cond, name)
	print(`  ok  {name}`)
end

local function flat(_: number): number
	return 0
end

local STILL: Reactions.Input = {
	chain = 0,
	phasing = false,
	finished = false,
	eyeX = 50,
	eyeY = 8,
	eyeZ = 80,
	bikeX = 36,
	bikeY = 3,
	bikeVy = 0,
}

local function with(changes: { [string]: any }): Reactions.Input
	local i: any = table.clone(STILL :: any)
	for k, v in changes do
		i[k] = v
	end
	return i
end

local function finite(v: number): boolean
	return v == v and math.abs(v) < 2000
end

local change: Reactions.Change = { dx = 0, dy = 0, dz = 0, turn = 0, opacity = 1, sx = 1, sy = 1, heat = 0, hot = { 0, 0, 0 } }

local function pose(p: Scenery.Piece, m: Reactions.Mood): Reactions.Change
	local c = change
	c.dx, c.dy, c.turn, c.opacity = Scenery.pose(p, m.t)
	c.dz, c.sx, c.sy, c.heat = 0, 1, 1, 0
	Reactions.pose(p, m, c)
	return c
end

local pieces: { [string]: { Scenery.Piece } } = {}
local used: { [string]: boolean } = {}
for _, skin in HudSkins.LIST do
	local all = Scenery.sky(skin.id)
	for index = 0, 3 do
		for _, p in Scenery.tile(skin.id, index, index * 100, index * 100 + 100, flat) do
			table.insert(all, p)
		end
	end
	pieces[skin.id] = all
	for _, p in all do
		local r = p.role
		if r then
			assert(Reactions.AWAKE[r.kind], `{skin.name}: nothing says when "{r.kind}" wakes`)
			assert(r.kind == "vent" or Reactions.ROLES[r.kind], `{skin.name}: unknown role "{r.kind}"`)
			used[r.kind] = true
		end
	end
end
for kind in Reactions.ROLES do
	assert(used[kind], `no piece plays "{kind}"`)
end
ok("every role is played, and known", true)

-- Everything at once, and each on its own, for as long as it takes.
local most = 0
local answered: { [string]: boolean } = {}
for _, skin in HudSkins.LIST do
	for _, case in { "land", "chain", "phase", "crash", "finish", "all" } do
		local all = case == "all"
		for flips = 1, if case == "land" or all then 5 else 1 do
			local m = Reactions.new(skin.id)
			Reactions.step(m, 1 / 60, STILL)
			if case == "land" or all then
				Reactions.land(m, flips, { x = 70, y = 20, z = -64 })
			end
			if case == "crash" or all then
				Reactions.crashed(m)
			end
			local input = with({
				chain = if case == "chain" or all then 12 else 0,
				phasing = case == "phase" or all,
				finished = case == "finish" or all,
				bikeVy = 40,
			})
			for step = 1, 60 do
				Reactions.step(m, 0.09, input)
				Reactions.draw(m)
				most = math.max(most, m.shown)
				if m.shown > 0 then
					answered[`{skin.id} {case}`] = true
				end
				for k = 1, m.shown do
					local q = m.show[k]
					assert(finite(q.x) and finite(q.y) and finite(q.rot) and q.w > 0 and q.h > 0, `{skin.name} {case}: broken piece`)
					assert(q.z <= Scenery.FRONT and q.z > Scenery.BACKDROP + 0.6, `{skin.name} {case}: extra piece at z {q.z}`)
					assert(q.opacity > 0 and q.opacity <= 1, `{skin.name} {case}: opacity {q.opacity}`)
				end
				if step % 4 == 0 then
					for _, p in pieces[skin.id] do
						if p.role and m.on[p.role.kind] then
							answered[`{skin.id} {case}`] = true
							local c = pose(p, m)
							assert(finite(p.x + c.dx) and finite(p.y + c.dy) and finite(c.turn), `{skin.name} {case}: {p.role.kind} flew off`)
							assert(c.sx > 0 and c.sy > 0 and c.sx < 4 and c.sy < 4, `{skin.name} {case}: {p.role.kind} is {c.sx} by {c.sy}`)
							assert(p.z + c.dz <= Scenery.FRONT, `{skin.name} {case}: {p.role.kind} in front of the track`)
							assert(c.opacity >= 0 and c.opacity <= 1 and c.heat >= 0 and c.heat <= 1)
						end
					end
				end
			end
		end
	end
end
ok(`extra pieces stay behind the track, {most} at most`, most < Reactions.MAX_SHOW)

for _, want in {
	" land", " chain", " phase", " crash",
	"cosmos land", "cosmos chain", "cosmos phase", "cosmos crash",
	"christmas land", "christmas chain", "christmas phase", "christmas crash",
	"arcade land", "arcade chain", "arcade phase", "arcade crash",
	"goop land", "goop chain", "goop phase", "goop crash",
	"thunder land", "thunder chain", "thunder phase", "thunder finish",
	"molten land", "molten chain",
	"laser land", "laser chain", "laser phase", "laser crash",
	"nature land", "water land",
	"clockwork land", "clockwork chain", "clockwork phase", "clockwork crash",
	"reaper land", "reaper chain", "reaper phase", "reaper crash",
	"seraph land", "seraph chain", "seraph phase", "seraph crash",
	"dragon land", "dragon chain", "dragon phase", "dragon crash",
} do
	assert(answered[want], `nothing happens: {want}`)
end
ok("each background answers what it should", true)

-- These never rest: an eye that follows you, and what goes round the moon.
local ALWAYS: { [string]: boolean } = { pupil = true, sleigh = true, wyrm = true }

-- When it's over everything is back where it was.
for _, skin in HudSkins.LIST do
	local m = Reactions.new(skin.id)
	Reactions.step(m, 1 / 60, with({ chain = 12, phasing = true, finished = true }))
	Reactions.land(m, 4, { x = 70, y = 20, z = -64 })
	Reactions.crashed(m)
	for _ = 1, 100 do
		Reactions.step(m, 0.1, STILL)
	end
	Reactions.draw(m)
	assert(m.shown == 0, `{skin.name}: extra pieces left over`)
	for kind, on in m.on do
		assert(not on or ALWAYS[kind], `{skin.name}: "{kind}" never rests`)
	end
end
ok("it all ends by itself", true)

-- No jump in what a reaction does as it ends: the last frame looks like the rest.
for _, skin in HudSkins.LIST do
	local m = Reactions.new(skin.id)
	Reactions.step(m, 1 / 60, STILL)
	Reactions.land(m, 4, nil)
	m.perfect = Reactions.perfectTime(m) - 0.02
	Reactions.step(m, 0.01, STILL)
	for _, p in pieces[skin.id] do
		local r = p.role
		if r and m.on[r.kind] and not ALWAYS[r.kind] then
			local _, _, _, usual = Scenery.pose(p, m.t)
			local c = pose(p, m)
			assert(math.abs(c.sx - 1) < 0.05 and math.abs(c.sy - 1) < 0.05 and math.abs(c.opacity - usual) < 0.05, `{skin.name}: {r.kind} jumps at the end`)
			assert(math.abs(math.sin(c.turn / 2)) < 0.05 or r.kind == "sight", `{skin.name}: {r.kind} ends turned`)
		end
	end
end
ok("reactions settle before they end", true)

-- Lightning: how bright all bolts together are may leap at most 3 times in any second.
for _, case in { { chain = 12, phasing = false }, { chain = 0, phasing = true }, { chain = 12, phasing = true } } do
	local m = Reactions.new("thunder")
	local leaps: { number } = {}
	local before = 0
	for step = 1, 60 * 20 do
		Reactions.step(m, 1 / 60, with(case :: any))
		Reactions.draw(m)
		local light = 0
		for k = 1, m.shown do
			light = math.max(light, m.show[k].opacity)
		end
		if light > before + 0.2 then
			table.insert(leaps, step / 60)
		end
		before = light
	end
	for i = 4, #leaps do
		assert(leaps[i] - leaps[i - 3] >= 0.95, "lightning flashes more than three times a second")
	end
end
ok("lightning never strobes", true)

-- The sleigh waits in front of the moon. After a perfect landing it flies round it: out one
-- side, behind it, back on the other side and to its place, in small steps.
do
	local moon, seat = nil, nil
	for _, p in pieces.christmas do
		if p.role and p.role.kind == "sleigh" then
			seat = seat or p
		elseif not p.role and p.shape == "disc" and p.z < -110 and p.w > 30 and p.opacity > 0.5 then
			moon = p
		end
	end
	assert(moon and seat, "no moon or no sleigh")
	local m = Reactions.new("christmas")
	local lastX, lastY = nil, nil
	-- Rides on for a while; says where the sleigh has been.
	local function ride(seconds: number): { [string]: boolean }
		local been = {}
		for _ = 1, math.round(60 * seconds) do
			Reactions.step(m, 1 / 60, STILL)
			local c = pose(seat, m)
			local x, y = seat.x + c.dx, seat.y + c.dy
			if lastX and lastY then
				assert(math.abs(x - lastX) + math.abs(y - lastY) < 4, `the sleigh jumps {x - lastX}, {y - lastY}`)
			end
			lastX, lastY = x, y
			local over = math.abs(x - moon.x) < moon.w * 0.3
			been.front = been.front or (over and seat.z + c.dz > moon.z + 0.5)
			been.behind = been.behind or (over and seat.z + c.dz < moon.z - 0.5)
			been.left = been.left or x < moon.x - moon.w * 0.7
			been.right = been.right or x > moon.x + moon.w * 0.7
			assert(math.abs(x) < 105 * Reactions.SKY_SCALE, "the sleigh leaves the sky")
			assert(seat.z + c.dz <= Scenery.FRONT and seat.z + c.dz > Scenery.BACKDROP + 0.6, "the sleigh leaves its layer")
		end
		return been
	end
	local function waits(been: { [string]: boolean }): boolean
		return not (been.behind or been.left or been.right)
	end
	assert(waits(ride(20)), "the sleigh flies without a perfect flip")
	for flips = 1, 4 do
		Reactions.land(m, flips, nil)
		local been = ride(Reactions.perfectTime(m) + 1)
		assert(been.front and been.behind and been.left and been.right, `{flips} flips: the sleigh doesn't go round the moon`)
		assert(waits(ride(5)), "the sleigh doesn't stop")
	end
	-- The next perfect landings come while it's still on its way.
	for _ = 1, 6 do
		Reactions.land(m, 1, nil)
		ride(1.7)
	end
	ride(Reactions.perfectTime(m) + 1)
	assert(waits(ride(5)), "the sleigh never comes back")
end
ok("a perfect flip sends the sleigh round the moon and back", true)
