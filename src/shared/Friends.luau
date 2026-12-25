--!strict
-- What riding with friends gives: extra XP for every run while a Roblox friend is on the
-- server, and runs counted toward the Friends achievements (and their ride). Never shards,
-- so a second account can't be used to farm them. Pure; who is friends with whom is in
-- server/FriendService.

local Friends = {}

-- Set by the server on each Player: how many of their friends are on this server.
Friends.ATTRIBUTE = "FriendsHere"

-- Extra XP with one friend, and with two or more.
Friends.ONE = 0.25
Friends.MORE = 0.5

-- A run must be worth this much XP by itself to count as one ridden together, so crashing
-- at the start over and over gets you nowhere.
Friends.MIN_RUN_XP = 20

-- The share of XP added with `count` friends around.
function Friends.bonus(count: number): number
	return if count >= 2 then Friends.MORE elseif count >= 1 then Friends.ONE else 0
end

-- The XP added on top of `xp`.
function Friends.extraXp(xp: number, count: number): number
	return math.floor(math.max(0, xp) * Friends.bonus(count) + 0.5)
end

function Friends.countsAsTogether(xp: number, count: number): boolean
	return count >= 1 and xp >= Friends.MIN_RUN_XP
end

-- "+25% XP"
function Friends.bonusText(count: number): string
	return `+{math.floor(Friends.bonus(count) * 100 + 0.5)}% XP`
end

return Friends
