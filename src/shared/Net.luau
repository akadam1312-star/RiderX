--!strict
-- Remote names. The server creates them; both sides look them up through here.

local Net = {}

Net.FOLDER = "Remotes"

Net.Names = {
	RequestStart = "RequestStart", -- client -> server: (levelId, again?) again = infinite on the road of the shared run you're racing
	Inputs = "Inputs", -- client -> server: (runId, firstTick, inputString)
	RunStarted = "RunStarted", -- server -> client: (runId, levelId, seed?) seed only for infinite
	Snapshot = "Snapshot", -- server -> client: (runId, BikeState), 10 Hz
	RunResult = "RunResult", -- server -> client: (runId, RunResult)
	Ghost = "Ghost", -- server -> client: (levelId, GhostData?, bestTicks?)
	Profile = "Profile", -- server -> client: (ProfileView)
	Shop = "Shop", -- client -> server: ("buy" | "equip" | "buyLegendary" (id, price seen) | "buyFx" | "equipFx" | "buySkin" | "equipSkin" | "buyShards", id) or ("open") or ("remind") the notification prompt was answered or ("offer") the TRY INFINITE card is up or ("setting", name, value)
	Debug = "Debug", -- client -> server: (action) - only works for debug users
	Market = "Market", -- server -> client: (Market.State) legendaries sold this hour
	Notice = "Notice", -- server -> client: (text) short message for the HUD
	Race = "Race", -- client -> server: ("join" | "leave" | "duel" (userId) | "accept" (userId) | "decline" (userId) | "pick" (levelId))
	RaceState = "RaceState", -- server -> client: (kind, data) queue / call / callEnd / invite / select / picks / chosen / countdown / finished / result / left
	Duels = "Duels", -- client -> server: () ready, sent once; server -> client: ({ Rivals.Row }) your duel records
	RacePos = "RacePos", -- server -> client: ({ RiderPos }) other racers, 10 Hz
	BoxOpened = "BoxOpened", -- server -> client: (reward) a loot box you opened; the client plays the opening
	Achievement = "Achievement", -- server -> client: (achievementId) just unlocked; the client shows a popup
	Challenge = "Challenge", -- server -> client: (kind, desc, shards) a daily or weekly challenge was just completed
	Streak = "Streak", -- server -> client: (day of the streak, shards) the day's first ride just paid
	Leaderboard = "Leaderboard", -- client -> server: (board) show me this one; server -> client: (Leaderboard.View)
	RunLink = "RunLink", -- client -> server: ("ready") once, or ("share", levelId) make a link to my best run; server -> client: (RunLink.Offer) the run your link points at, or (text) what came of sharing
	Spectate = "Spectate", -- client -> server: ("watch", userId) or ("stop"), only for the game's owner; server -> client: ("allowed") / ("run", run so far) / ("ticks", inputs, BikeState) / ("page", score) / ("over", reason?) / ("gone", userId)
	FriendScore = "FriendScore", -- server -> client: (name, score) the friend whose infinite best to go after
	Film = "Film", -- client -> server: ("part", levelId, index) / ("crash") / ("off") where the next runs start, or ("pause"), only for the game's owner; server -> client: ("allowed")
	Clicks = "Clicks", -- client -> server: ("mouse" | "touch" | "pad", { button }) what was pressed since the last one, for the owner's player lookup
	Lookup = "Lookup", -- client -> server: ("list") / ("find", username) / ("user", userId), only for the game's owner; server -> client: ("allowed") / ("list", { LookupService.Listed }) / ("player", PlayerReport.Report) / ("none", why)
	InfinitePage = "InfinitePage", -- server -> client: (runId, pageCount, score) build the next infinite page
}

return Net
