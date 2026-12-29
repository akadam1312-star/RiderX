--!strict
-- Loot box opening: the crate never sinks through the floor, the light never gives the
-- prize away early, nothing jumps between frames, and the prize ends up whole and
-- facing you.

local BoxShow = require("../src/shared/BoxShow")

print("BoxShow")

local Shatter = require("../src/shared/Shatter")

local DT = 1 / 60

for tier = 0, 5 do
	local taps = BoxShow.tapsFor(tier)
	assert(taps >= 2 and taps <= 6, "a few taps, never a chore")

	-- The light: only climbs, stays below the prize until the last tap, ends on it.
	local last = 0
	for tap = 0, taps do
		local h = BoxShow.hint(tier, tap)
		assert(h >= last or tap == 0, "the light never steps back down")
		last = h
		if tier >= 2 and tap < taps then
			assert(h >= 1 and h < tier, "only the last tap shows the real rarity")
		end
	end
	assert(last == tier, "ends on the prize's rarity")

	-- A whole opening with a tap every half second.
	local prev: BoxShow.Crate? = nil
	local t, tap, tapped, charge = 0, 0, 10, 0
	while charge < 1 do
		local c = BoxShow.crate(tier, t, tap, tapped, charge)
		assert(c.y >= -1e-6, "never through the floor")
		assert(c.wide > 0.4 and c.wide < 1.4 and c.tall > 0.4 and c.tall < 1.4, "squash stays sensible")
		assert(c.gap >= -1e-6 and c.gap < 1.2, "the lid stays on")
		if prev and t - DT > BoxShow.DROP and tapped > DT * 1.5 then
			assert(math.abs(c.y - prev.y) < 0.6 and math.abs(c.tall - prev.tall) < 0.15, "no jumps between frames")
		end
		prev = c
		t += DT
		tapped += DT
		if tap >= taps then
			charge += DT / BoxShow.CHARGE[tier]
		elseif t > 1 and tapped > 0.5 then
			tap += 1
			tapped = 0
		end
	end
	-- Winding up ends on whole turns, so the front wall still faces you.
	local wound = BoxShow.crate(tier, 5, taps, 9, 1)
	local still = BoxShow.crate(tier, 5, taps, 9, 0)
	local turns = (wound.yaw - still.yaw) / (2 * math.pi)
	assert(math.abs(turns - math.round(turns)) < 1e-6, "ends facing you")

	-- The glass: whole at first, cracks only ever spread, and it never looks finished early.
	assert(BoxShow.cracks(tier, 0, 10, 0) == 0, "whole glass before the first tap")
	local shown = 0
	for n = 1, taps do
		for _, since in { 0, 0.02, 0.1, 1 } do
			local c = BoxShow.cracks(tier, n, since, 0)
			assert(c >= shown - 1e-6 and c < 0.85, "cracks spread, and leave some for the wind-up")
			shown = c
		end
	end
	assert(BoxShow.cracks(tier, taps, 9, 1) == 1, "cracked all over when it bursts")

	-- Slow motion: time never stops or runs backwards, and it's over within a second.
	local shownTime = 0
	for i = 0, 60 do
		local speed = BoxShow.speed(tier, i * DT)
		assert(speed > 0 and speed <= 1, "always moving on")
		shownTime += speed * DT
	end
	assert(BoxShow.speed(tier, 1) == 1 and shownTime > 0.4, "back to normal soon")
	assert(tier >= 3 or math.abs(shownTime - 61 * DT) < 1e-6, "only for an epic or better")

	-- Flying glass: starts in the pane, flies away from the box, ends invisible.
	for _, s in Shatter.new(3, 230, 172, 28, 0, 12).shards do
		local a, b = BoxShow.glass(tier, s, 0), BoxShow.glass(tier, s, 0.4)
		assert(a.x == 0 and a.y == 0 and a.z == 0 and a.rx == 0 and a.fade == 0, "breaks where it was")
		assert(b.z > 1, "flies outward")
		assert(BoxShow.glass(tier, s, BoxShow.GLASS_GONE).fade >= 1, "all gone")
	end

	-- Pieces: start in place, end gone.
	for _, f in { BoxShow.wall, BoxShow.lid } do
		local a, b = f(tier, 0), f(tier, BoxShow.PIECES_GONE)
		assert(math.abs(a.x) + math.abs(a.y) + math.abs(a.turn) + a.fade < 1e-6, "bursts from where it was")
		assert(b.fade >= 1, "pieces are gone")
	end

	-- Ride: from nothing and pure light to full size in its own colours, before you can close it.
	assert(BoxShow.ride(tier, 0).scale == 0 and BoxShow.ride(tier, 0).light == 1, "starts as light")
	local done = BoxShow.ride(tier, BoxShow.SETTLE[tier])
	assert(done.scale == 1 and done.light == 0, "whole and in colour once you can close it")
	for i = 0, 300 do
		assert(math.abs(BoxShow.ride(tier, 1.3 + i * DT).yaw) < 0.6, "keeps showing its side")
	end
end

-- Shards: all full size and spread round the ring once the count has finished.
for _, n in { 1, 3, 8, 12 } do
	for i = 1, n do
		local _, _, _, scale = BoxShow.shard(i, n, BoxShow.SETTLE[0])
		assert(scale == 1, "every shard is out")
	end
end
assert(BoxShow.COUNT_FROM + BoxShow.COUNT_SECONDS < BoxShow.SETTLE[0], "the count ends before you can close it")

-- A recolor: untouched before the sweep, nose first, all painted and cooled before you can close it.
for i = 0, 10 do
	local along = i / 10
	local mix, hot = BoxShow.repaint(along, BoxShow.RECOLOR_AT)
	assert(mix < 0.01 and hot < 0.25, "starts in the ordinary paint")
	mix, hot = BoxShow.repaint(along, BoxShow.RECOLOR_AT + BoxShow.RECOLOR_SECONDS + 0.4)
	assert(mix == 1 and hot < 0.01, "ends in its own")
end
assert(BoxShow.repaint(0, BoxShow.RECOLOR_AT + 0.3) > BoxShow.repaint(1, BoxShow.RECOLOR_AT + 0.3), "nose first")
assert(BoxShow.RECOLOR_SETTLE > BoxShow.RECOLOR_AT + BoxShow.RECOLOR_SECONDS + 0.4, "you see it before you can close it")
for tier = 1, 5 do
	assert(BoxShow.RECOLOR_AT > 0.8 + 0.12 * tier and BoxShow.ride(tier, BoxShow.RECOLOR_AT).light == 0, "the ordinary paint has sunk in first")
end
print("  ok")
