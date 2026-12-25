--!strict
-- Shop hover previews of the win animations: every pose is sane, each loop starts and
-- ends on the same frame (no jump when it repeats), the poster frame shows the ride
-- whole, and each preview actually does its thing.

local WinAnims = require("../src/shared/WinAnims")
local WinPreview = require("../src/shared/WinPreview")

print("WinPreview")

local FIELDS = {
	"x",
	"y",
	"angle",
	"sx",
	"sy",
	"burst",
	"tint",
	"barX",
	"barTilt",
	"barBreak",
	"barFade",
	"flash",
	"fire",
	"won",
	"hide",
	"ring",
	"fw",
	"vortex",
	"thrust",
	"front",
	"jets",
	"zoom",
	"cuts",
	"dragon",
	"roar",
	"eyes",
	"z",
	"turn",
	"chain",
	"krampus",
	"fall",
	"den",
	"tree",
	"strung",
	"lit",
	"globe",
}
local UNIT = { "burst", "tint", "barBreak", "barFade", "flash", "fire", "won", "hide", "ring", "fw", "vortex", "thrust", "front", "jets", "zoom", "cuts", "dragon", "roar", "eyes", "chain", "krampus", "fall", "den", "tree", "strung", "lit", "globe" }

local function get(p: WinPreview.Pose, k: string): number
	return (p :: any)[k] :: number
end

-- Every shop win animation has a preview.
for _, a in WinAnims.LIST do
	assert(WinPreview.isKind(a.id), `{a.id} has a preview`)
end

local PERIOD = WinPreview.PERIOD
local STEPS = 340
for _, a in WinAnims.LIST do
	local kind = a.id
	local maxBurst, maxFlash, maxWon, minSy, maxSx, maxTilt, maxBreak, maxFire, maxSwing =
		0, 0, 0, math.huge, 0, 0, 0, 0, 0
	local maxCuts, maxDragon, maxRoar, maxZoom = 0, 0, 0, 0
	local maxFront, maxJets, frontAtWon = 0, 0, 0
	local maxRing, maxFw, maxVortex, maxThrust, maxY, maxShells, maxBursts, spin = 0, 0, 0, 0, 0, 0, 0, 0
	local maxOf: { [string]: number } = {}
	local lastAngle = 0
	local prev: WinPreview.Pose? = nil
	for i = 0, STEPS do
		local t = PERIOD * i / STEPS
		local p = WinPreview.pose(kind, t)
		for _, k in FIELDS do
			local v = get(p, k)
			assert(v == v and v > -math.huge and v < math.huge, `{kind} {k} finite at {t}`)
		end
		for _, k in UNIT do
			local v = get(p, k)
			assert(v >= -1e-6 and v <= 1 + 1e-6, `{kind} {k} in 0..1 at {t} ({v})`)
			maxOf[k] = math.max(maxOf[k] or 0, v)
		end
		assert(p.sx > 0.1 and p.sy > 0.1, `{kind} ride keeps a size at {t}`)
		assert(p.y >= p.sy * WinPreview.WHEEL - 1e-6, `{kind} ride stays above the ground at {t}`)
		-- Smooth while the ride is visible: no teleports between 10 ms frames.
		if prev and p.hide < 0.99 and prev.hide < 0.99 then
			assert(math.abs(p.x - prev.x) < 1.5, `{kind} ride jumps at {t}`)
			assert(math.abs(p.y - prev.y) < 1.5, `{kind} ride jumps up at {t}`)
		end
		prev = p
		maxBurst = math.max(maxBurst, p.burst)
		maxFlash = math.max(maxFlash, p.flash)
		maxWon = math.max(maxWon, p.won)
		minSy = math.min(minSy, p.sy)
		maxSx = math.max(maxSx, p.sx)
		maxTilt = math.max(maxTilt, p.barTilt)
		maxBreak = math.max(maxBreak, p.barBreak)
		maxFire = math.max(maxFire, p.fire)
		maxSwing = math.max(maxSwing, math.abs(p.angle))
		maxFront = math.max(maxFront, p.front)
		maxJets = math.max(maxJets, p.jets)
		maxCuts = math.max(maxCuts, p.cuts)
		maxZoom = math.max(maxZoom, p.zoom)
		assert(p.zoom < 0.01 or p.barBreak == 0 and p.hide < 0.01, `{kind} zooms in on the ride before the bar goes, at {t}`)
		maxDragon = math.max(maxDragon, p.dragon)
		maxRoar = math.max(maxRoar, p.roar)
		if p.won > 0.99 then
			frontAtWon = math.max(frontAtWon, p.front)
		end
		maxRing = math.max(maxRing, p.ring)
		maxFw = math.max(maxFw, p.fw)
		maxVortex = math.max(maxVortex, p.vortex)
		maxThrust = math.max(maxThrust, p.thrust)
		maxY = math.max(maxY, p.y)
		local shells = WinPreview.shells(p.fw)
		maxShells = math.max(maxShells, #shells)
		for _, s in shells do
			assert(s.burst >= 0 and s.burst <= 1, `{kind} shell burst in 0..1 at {t}`)
			if s.burst > 0 then
				maxBursts = math.max(maxBursts, s.burst)
			end
		end
		-- Total turning, counting only steps that aren't a hidden snap back to upright.
		local da = p.angle - lastAngle
		if math.abs(da) < 1 then
			spin += math.abs(da)
		end
		lastAngle = p.angle
	end
	assert(maxWon > 0.99, `{kind} shows YOU WON`)
	assert(maxFlash > 0.3, `{kind} has an impact flash`)

	-- Loops cleanly: the last frame is the first frame.
	local first, last = WinPreview.pose(kind, 0), WinPreview.pose(kind, PERIOD - 1e-4)
	for _, k in FIELDS do
		assert(math.abs(get(first, k) - get(last, k)) < 0.02, `{kind} loops cleanly on {k}`)
	end
	-- Poster frame: the ride whole, at normal size, bar standing, no effects.
	local poster = WinPreview.pose(kind, WinPreview.POSTER_T)
	assert(poster.burst == 0 and poster.sx == 1 and poster.sy == 1 and poster.hide == 0, `{kind} poster is plain`)
	assert(poster.barTilt == 0 and poster.barFade == 0 and poster.won == 0, `{kind} poster bar stands`)

	if kind == "headon" then
		assert(maxFront > 0.99 and frontAtWon > 0.99 and maxJets > 0.9, "headon: seen from the front, between jets")
	else
		assert(maxFront == 0, `{kind} is seen from the side`)
	end
	if kind == "squish" then
		assert(minSy < 0.4 and maxTilt > 1.2, "squish: the bar falls and flattens the ride")
	elseif kind == "breakthrough" then
		assert(maxBreak > 0.9 and maxFire > 0.9, "breakthrough: the bar breaks and the ride burns")
	elseif kind == "reassemble" then
		assert(maxBurst > 0.95 and maxSwing > 0.2, "reassemble: blows apart, then swings")
	elseif kind == "monster" then
		assert(maxSx > 1.9, "monster: the ride grows huge")
	elseif kind == "fireworks" then
		assert(maxFw > 0.9 and maxShells >= 2 and maxBursts > 0.9, "fireworks: several shells go up and burst")
		assert(maxSwing > 0.3, "fireworks: pops a wheelie")
	elseif kind == "liftoff" then
		assert(maxThrust > 0.99 and maxRing > 0.9, "liftoff: engines fire and the launch kicks up a shockwave")
		assert(maxY > 12, "liftoff: the ride leaves the top of the window")
	elseif kind == "slam" then
		assert(spin > 3 * 2 * math.pi - 0.5, `slam: three full backflips ({spin})`)
		assert(maxRing > 0.9 and minSy < 0.7, "slam: lands with a squash and a shockwave")
	elseif kind == "blackhole" then
		assert(maxVortex > 0.99, "blackhole: the hole opens")
		assert(WinPreview.pose(kind, 1.4).hide > 0.99, "blackhole: the ride is swallowed")
	elseif kind == "cuts" then
		assert(maxCuts > 0.99 and maxBreak > 0.99, "cuts: the whole storm, then the bar blows up")
		assert(WinPreview.pose(kind, 1).hide > 0.99, "cuts: the ride is out of sight during the storm")
		assert(maxZoom > 0.99, "cuts: a close look at the ride before the bar blows up")
	elseif kind == "dragon" then
		assert(maxDragon > 0.99 and maxRoar > 0.99 and maxBreak > 0.99, "dragon: flies its whole path and roars")
		assert(maxY > 4, "dragon: it carries the ride up")
	elseif kind == "naughty" then
		assert(maxOf.chain > 0.99 and maxOf.krampus > 0.99 and maxRoar > 0.99, "naughty: chained up, Krampus comes and roars")
		assert(maxOf.fall > 0.99 and maxOf.den > 0.99, "naughty: down the pit, and he comes up again behind")
	elseif kind == "snowglobe" then
		assert(maxOf.tree > 0.99 and maxOf.strung > 0.99 and maxOf.lit > 0.99, "snowglobe: the tree grows, is hung with lights and lit")
		assert(maxOf.globe > 0.99 and maxY > 4, "snowglobe: over the top, and it is all in a globe")
	end
end

-- Unknown kinds fall back to the plain frame instead of erroring.
assert(WinPreview.pose("nope", 1).sx == 1, "unknown kind is plain")
print("  ok")
