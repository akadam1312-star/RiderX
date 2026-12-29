--!strict
-- The notification that a player's streak is waiting, one day after they last rode. Roblox
-- holds it until then (Open Cloud, "scheduleTime"), so it doesn't matter that no server knows
-- the player by that time. Riding again calls it off and plans the next, so nobody is reminded
-- of a day they have already ridden.
--
-- Roblox only delivers to players of 13 and up who allowed notifications for this game, at
-- most one a day, and checks that itself. All of this is off until Config.Reminder.messageId
-- is set; docs/streak-reminders.md has the steps.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Profiles = require("./Profiles")
local Streak = require(ReplicatedStorage.Shared.Streak)

local StreakReminder = {}

local API = "https://apis.roblox.com/cloud/v2"

local busy: { [Player]: boolean } = {} -- one at a time each, or two could both be waiting
local answered: { [Player]: boolean } = {} -- the prompt counts once per visit
local warned = false

local function isOn(): boolean
	return Config.Reminder.messageId ~= "" and not RunService:IsStudio()
end

-- Yields. Returns the decoded answer, or nil if it didn't work.
local function post(path: string, body: { [string]: any }): any?
	local ok, result = pcall(function(): any
		local response = HttpService:RequestAsync({
			Url = API .. path,
			Method = "POST",
			Headers = {
				["Content-Type"] = "application/json",
				["x-api-key"] = HttpService:GetSecret(Config.Reminder.secret),
			} :: any,
			Body = HttpService:JSONEncode(body),
		})
		local answer = response.Body or ""
		if not response.Success then
			-- 401 and 403 can be the key, but also a player who doesn't take notifications.
			error(`HTTP {response.StatusCode}: {string.sub(answer, 1, 200)}`, 0)
		end
		return HttpService:JSONDecode(answer)
	end)
	if ok then
		return result
	end
	if not warned then
		warned = true -- most players don't take notifications: say it once, not for each
		warn(`[StreakReminder] {path}: {result}`)
	end
	return nil
end

local function plan(player: Player)
	local p = Profiles.get(player)
	if not p then
		return
	end
	local now = os.time()
	local old = p.streak.reminder
	local nextDay = p.streak.count + 1
	if old ~= "" then
		-- Fails if it was sent already, which is just as good.
		post(`/notifications/{HttpService:UrlEncode(old)}:cancel`, {})
	end
	local created = post(`/users/{player.UserId}/notifications`, {
		source = { universe = `universes/{game.GameId}` },
		payload = {
			type = "MOMENT",
			messageId = Config.Reminder.messageId,
			scheduleTime = DateTime.fromUnixTimestamp(Streak.remindAt(now)):ToIsoDate(),
			parameters = {
				day = { int64Value = nextDay },
				shards = { int64Value = Streak.shardsFor(nextDay) },
			},
			analyticsData = { category = "Daily streak" },
		},
	})
	local id = if typeof(created) == "table" then (created :: any).id else nil
	Profiles.setReminder(player, if typeof(id) == "string" then id else "")
end

-- Plan the reminder for tomorrow, in place of one still waiting. Doesn't yield.
function StreakReminder.schedule(player: Player)
	if not isOn() or busy[player] then
		return
	end
	busy[player] = true
	task.spawn(function()
		local ok, err = pcall(plan, player)
		busy[player] = nil
		if not ok then
			warn(`[StreakReminder] {err}`)
		end
	end)
end

-- The player just answered Roblox's question whether they want notifications. If they rode
-- today, that ride's reminder was refused; try it again.
function StreakReminder.onAnswered(player: Player)
	local p = Profiles.get(player)
	if answered[player] or not p or p.streak.reminder ~= "" or not Streak.today(p.streak, os.time()).done then
		return
	end
	answered[player] = true
	StreakReminder.schedule(player)
end

function StreakReminder.forget(player: Player)
	busy[player] = nil
	answered[player] = nil
end

return StreakReminder
