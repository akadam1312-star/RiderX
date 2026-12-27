--!strict
-- The one-time offer to try infinite mode: who gets the card, and that its goal pays once.

local HudSkins = require("../src/shared/HudSkins")
local InfiniteOffer = require("../src/shared/InfiniteOffer")
local LessonArt = require("../src/shared/LessonArt")
local LevelRegistry = require("../src/shared/LevelRegistry")
local ProfileData = require("../src/shared/ProfileData")

print("InfiniteOffer")

local GOAL, PAY = InfiniteOffer.TARGET, InfiniteOffer.SHARDS
local function reload(p: ProfileData.Profile): ProfileData.Profile
	return ProfileData.read(ProfileData.toStored(p, nil), 1)
end

-- Who gets it.
local p = ProfileData.new()
assert(ProfileData.offerState(p) == "none", "not before a level is finished")
table.insert(p.cleared, LevelRegistry.DEFAULT_ID)
assert(ProfileData.offerState(p) == "none", "the tutorial doesn't count")
assert(not ProfileData.offerInfinite(p) and not p.infiniteOffered, "can't be asked for early")
assert(ProfileData.payInfiniteOffer(p, 500) == 0, "nothing to win before the card")
for n = 1, InfiniteOffer.AFTER do
	assert(ProfileData.offerState(p) == "none", `too early after {n - 1} levels`)
	table.insert(p.cleared, LevelRegistry.ORDER[n + 1])
end
assert(InfiniteOffer.AFTER >= 2 and ProfileData.offerState(p) == "ready", "once they're into the levels")
local veteran = reload(p)
veteran.bestInfinite = 3
assert(ProfileData.offerState(veteran) == "none" and ProfileData.payInfiniteOffer(veteran, 99) == 0, "not if you know infinite")

-- Shown once, and the goal pays once.
assert(ProfileData.offerInfinite(p) and not ProfileData.offerInfinite(p), "shown once")
p = reload(p)
assert(ProfileData.offerState(p) == "open", "saved as shown")
p.bestInfinite = GOAL - 1
assert(ProfileData.payInfiniteOffer(p, GOAL - 1) == 0, "one point short")
local before = ProfileData.balance(p, 0)
local elsewhere = reload(p) -- the same player on another server
assert(ProfileData.payInfiniteOffer(p, GOAL) == PAY and ProfileData.balance(p, 0) == before + PAY, "pays at the goal")
assert(ProfileData.payInfiniteOffer(p, 999) == 0, "only once")
assert(ProfileData.balance(reload(p), 0) == before + PAY, "the shards are saved")
ProfileData.payInfiniteOffer(elsewhere, GOAL)
local merged = ProfileData.merge(elsewhere, p)
assert(ProfileData.balance(merged, 0) == before + PAY and ProfileData.offerState(merged) == "done", "merging doesn't pay twice")
print("  ok  offered once, paid once")

-- What the end of a run says.
assert(InfiniteOffer.line("none", 3, 0) == nil and InfiniteOffer.line("done", 3, 0) == nil)
assert(InfiniteOffer.line("open", GOAL - 1, 0) == `1 more point for {PAY} shards`)
assert(InfiniteOffer.line("open", 5, 0) == `{GOAL - 5} more points for {PAY} shards`)
assert(InfiniteOffer.line("open", GOAL, PAY) == `{GOAL} points reached: +{PAY} shards!`)

-- The picture on the card: stays on its sheet, and comes round without a jump.
assert(LessonArt.has("endless"))
local length = LessonArt.length("endless")
local sheet = LessonArt.sheet(false)
local most = 0
local lastX, lastY, lastTurn: number? = 0, 0, nil
for i = 0, 240 do
	LessonArt.paint(sheet, "endless", HudSkins.LIST[i % #HudSkins.LIST + 1].id, length * i / 120)
	most = math.max(most, sheet.canvas.count)
	for j = 1, sheet.canvas.count do
		local s = sheet.canvas.shapes[j]
		assert(s.x == s.x and s.y == s.y and s.w == s.w, "not a number")
		assert(s.x > 0 and s.x < LessonArt.W and s.y > -5 and s.y < LessonArt.H, `off its sheet at {i}: {s.x}, {s.y}`)
	end
	-- The first shapes after the ground are the bike's: its two wheels are the first rings.
	local rings = {}
	for j = 1, sheet.canvas.count do
		if sheet.canvas.shapes[j].ring > 0 then
			table.insert(rings, sheet.canvas.shapes[j])
		end
	end
	local x, y = (rings[1].x + rings[2].x) / 2, (rings[1].y + rings[2].y) / 2
	local turn = math.atan2(rings[1].y - rings[2].y, rings[2].x - rings[1].x)
	local was = lastTurn
	if was then
		local spun = math.abs((turn - was + math.pi) % (2 * math.pi) - math.pi)
		assert(math.abs(x - lastX) < 1 and math.abs(y - lastY) < 16 and spun < 0.45, `the bike jumps at {i}`)
	end
	lastX, lastY, lastTurn = x, y, turn
end
assert(most <= 90, `{most} shapes is a lot`)
print(`  ok  the picture loops, {most} shapes at most`)
