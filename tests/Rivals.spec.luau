--!strict
-- Duel records between two players: counting, merging two copies, the limit, and the text
-- a friend's invite carries.

local ProfileData = require("../src/shared/ProfileData")
local Rivals = require("../src/shared/Rivals")

print("Rivals")

local function ok(name: string, cond: boolean)
	if not cond then
		error(`FAILED: {name}`, 0)
	end
	print(`  ok  {name}`)
end

do
	local r: Rivals.Records = {}
	Rivals.add(r, 7, "Bob", "won", 10)
	Rivals.add(r, 7, "Bob", "lost", 11)
	Rivals.add(r, 7, "Bobby", "none", 12)
	Rivals.add(r, 8, "Cy", "won", 5)
	local bob = Rivals.get(r, 7) :: Rivals.Record
	ok("played, won and lost are counted", bob.played == 3 and bob.won == 1 and bob.lost == 1)
	ok("the name follows them", bob.name == "Bobby" and Rivals.score(bob) == "You 1 - 1 Bobby")
	ok("nobody else is touched", (Rivals.get(r, 8) :: Rivals.Record).played == 1 and Rivals.get(r, 9) == nil)
	local rows = Rivals.rows(r)
	ok("latest first", #rows == 2 and rows[1].id == 7 and rows[2].id == 8)
end

do
	local a, b = ProfileData.new(), ProfileData.new()
	Rivals.add(a.rivals, 7, "Bob", "won", 10)
	Rivals.add(b.rivals, 7, "Bob", "won", 10)
	Rivals.add(b.rivals, 7, "Bob", "lost", 20)
	Rivals.add(b.rivals, 8, "Cy", "lost", 20)
	local back = ProfileData.sanitize(ProfileData.toStored(b, nil))
	ok("saved with the profile", (Rivals.get(back.rivals, 7) :: Rivals.Record).played == 2)
	local m = ProfileData.merge(a, back).rivals
	local bob = Rivals.get(m, 7) :: Rivals.Record
	ok("merging never counts a duel twice", bob.played == 2 and bob.won == 1 and bob.lost == 1)
	ok("and loses nobody", Rivals.get(m, 8) ~= nil)
end

do
	local r: Rivals.Records = {}
	for i = 1, Rivals.MAX + 5 do
		Rivals.add(r, i, "P", "won", i)
	end
	ok("the oldest go beyond the limit", #Rivals.rows(r) == Rivals.MAX and Rivals.get(r, 5) == nil and Rivals.get(r, 6) ~= nil)
	local odd = { ["7"] = { played = 0 / 0 }, ["8"] = 3, x = { played = 1 }, ["9"] = { played = 2, won = -4 } }
	local clean = Rivals.sanitize(odd)
	ok("bad data is dropped", #Rivals.rows(clean) == 1 and (Rivals.get(clean, 9) :: Rivals.Record).won == 0)
end

do
	local from, toDuel = Rivals.invitedBy(Rivals.inviteData(352702038, true))
	ok("a duel invite says who sent it", from == 352702038 and toDuel)
	from, toDuel = Rivals.invitedBy(Rivals.inviteData(352702038, false))
	ok("so does one just to ride", from == 352702038 and not toDuel)
end
ok("other launch data is ignored", Rivals.invitedBy("") == nil and Rivals.invitedBy(nil) == nil and Rivals.invitedBy("duel:x") == nil and Rivals.invitedBy("free:7") == nil)
