--!strict
-- Profiles on join/leave, the shop (buy and equip rides, the legendary market, shard
-- packs) and the debug menu.
-- Every request is checked here; the client only asks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AchievementService = require("./AchievementService")
local Achievements = require(ReplicatedStorage.Shared.Achievements)
local Challenges = require(ReplicatedStorage.Shared.Challenges)
local Config = require(ReplicatedStorage.Shared.Config)
local EasterEggs = require(ReplicatedStorage.Shared.EasterEggs)
local FriendService = require("./FriendService")
local HudSkins = require(ReplicatedStorage.Shared.HudSkins)
local LegendaryMarket = require("./LegendaryMarket")
local Market = require(ReplicatedStorage.Shared.Market)
local Owner = require("./Owner")
local Profiles = require("./Profiles")
local Purchases = require("./Purchases")
local Remotes = require("./Remotes")
local ShardPacks = require(ReplicatedStorage.Shared.ShardPacks)
local StreakReminder = require("./StreakReminder")
local Telemetry = require("./Telemetry")
local Vehicles = require(ReplicatedStorage.Shared.Vehicles)
local WinAnims = require(ReplicatedStorage.Shared.WinAnims)

local ShopService = {}

local REQUEST_COOLDOWN = 0.25 -- seconds between shop/debug requests per player
local lastRequest: { [Player]: number } = {}
local buying: { [Player]: boolean } = {} -- a legendary purchase is on its way

function ShopService.isDebugUser(player: Player): boolean
	return RunService:IsStudio() or Owner.isCrew(player) or table.find(Config.DEBUG_USER_IDS, player.UserId) ~= nil
end

function ShopService.sendProfile(player: Player)
	-- Anything that changes the profile ends up here, so it's where collection and
	-- level achievements (and ones earned before achievements existed) and menu
	-- features unlock.
	AchievementService.check(player)
	Profiles.unlockMenu(player)
	Telemetry.update(player)
	local view = Profiles.view(player, ShopService.isDebugUser(player))
	if view then
		Remotes.Profile:FireClient(player, view)
	end
end

local function notice(player: Player, text: string)
	Remotes.Notice:FireClient(player, text)
end

local function throttled(player: Player): boolean
	local now = os.clock()
	if now - (lastRequest[player] or -math.huge) < REQUEST_COOLDOWN then
		return true
	end
	lastRequest[player] = now
	return false
end

local function openBox(player: Player)
	local r = Profiles.openBox(player)
	Telemetry.earned(player, "Loot boxes")
	if not r then
		notice(player, "No loot boxes to open")
	else
		-- The client shows the box and plays the opening; the prize is already banked.
		Remotes.BoxOpened:FireClient(player, r)
	end
	ShopService.sendProfile(player)
end

-- Yields. Buy a legendary for at most `seen`, the price the player clicked on.
local function buyLegendary(player: Player, v: Vehicles.Vehicle, seen: number)
	local function refuse(reason: string)
		notice(player, reason)
		LegendaryMarket.send(player) -- their price or stock may be out of date
		ShopService.sendProfile(player)
	end
	-- Check what can be checked first, so a hopeless click never moves the price.
	local price = LegendaryMarket.price(v.id)
	local p = Profiles.get(player)
	if not p then
		refuse("Profile still loading")
		return
	elseif not price then
		refuse(`{v.name} isn't in stock right now`)
		return
	elseif table.find(p.owned, v.id) then
		refuse("Already owned")
		return
	elseif Profiles.balance(p, player.UserId) < price then
		refuse("Not enough shards")
		return
	end
	local sale, cost = LegendaryMarket.claim(v.id, seen)
	if not sale then
		refuse(if cost then `Someone got there first! {v.name} is now {cost} shards` else `{v.name} just left the market`)
		return
	end
	-- Checks everything again: shards may have been spent while the claim went through.
	local ok, reason = Profiles.buy(player, v.id, sale.price)
	if not ok then
		LegendaryMarket.cancel(sale)
		refuse(reason or "Can't buy that")
		return
	end
	Telemetry.bought(player, `Ride: {v.name}`, `Ride, {v.rarity}`, sale.price)
	notice(player, `Unlocked {v.name} for {sale.price} shards!`)
	ShopService.sendProfile(player)
end

local function onShop(player: Player, action: unknown, vehicleId: unknown, value: unknown)
	if action == "setting" then
		-- Not throttled (quick toggles must all land; saves coalesce anyway), and no
		-- profile resend: the client already shows the new value.
		Profiles.setSetting(player, vehicleId, value)
		return
	end
	if action == "egg" then
		-- A menu secret. Only the first find of each does anything, so no throttle.
		local found = typeof(vehicleId) == "string" and Profiles.findEgg(player, vehicleId)
		local egg = found and EasterEggs.get(vehicleId :: string)
		if found and egg then
			notice(player, `Secret found: {egg.name}  ({found}/{EasterEggs.COUNT})`)
			ShopService.sendProfile(player) -- unlocks the egg achievements and their ride
		end
		return
	end
	if action == "offer" then
		-- The TRY INFINITE card came up. Only counts once, so no throttle.
		if Profiles.offerInfinite(player) then
			ShopService.sendProfile(player)
		end
		return
	end
	if action == "nudge" then
		-- The card that points at the next level came up. Only counts a few times.
		Profiles.countNudge(player)
		return
	end
	if action == "firstRide" then
		-- So did the one to pick a first ride. Picking one is an ordinary "buy".
		Profiles.showFirstRide(player)
		return
	end
	if throttled(player) then
		return
	end
	if action == "remind" then
		StreakReminder.onAnswered(player)
		return
	end
	if action == "open" then
		openBox(player)
		return
	end
	if typeof(vehicleId) ~= "string" or #vehicleId > 32 then
		return
	end
	if action == "buyShards" then
		local problem = Purchases.prompt(player, vehicleId)
		if problem then
			notice(player, problem)
		end
		return
	end
	if action == "buyFx" or action == "equipFx" then
		local a = WinAnims.get(vehicleId)
		if action == "buyFx" and a then
			local ok, reason = Profiles.buyFx(player, vehicleId)
			if ok then
				Telemetry.bought(player, `Win animation: {a.name}`, "Win animation", a.price)
			end
			notice(player, if ok then `Unlocked {a.name}!` else reason or "Can't buy that")
		elseif action == "equipFx" and (a or vehicleId == "") then
			Profiles.equipFx(player, vehicleId)
		end
		ShopService.sendProfile(player)
		return
	end
	if action == "buySkin" or action == "equipSkin" then
		if action == "buySkin" then
			local s = HudSkins.forSale(vehicleId)
			local ok, reason = Profiles.buySkin(player, vehicleId)
			if ok and s then
				Telemetry.bought(player, `GUI skin: {s.name}`, "GUI skin", s.price)
			end
			notice(player, if ok and s then `Unlocked {s.name}!` else reason or "Can't buy that")
		else
			Profiles.equipSkin(player, vehicleId) -- checks you own it
		end
		ShopService.sendProfile(player)
		return
	end
	local v = Vehicles.get(vehicleId)
	if not v then
		return
	end
	if action == "buyLegendary" then
		if not Market.isTraded(v) or typeof(value) ~= "number" or value ~= value or buying[player] then
			return
		end
		buying[player] = true
		local ok, err = pcall(buyLegendary, player, v, value)
		buying[player] = nil
		if not ok then
			warn(`[Shop] buying {v.id} failed: {err}`)
		end
		return
	end
	if action == "buy" then
		if not Market.isAlwaysSold(v) then
			notice(player, "That one isn't sold here")
			ShopService.sendProfile(player)
			return
		end
		local ok, reason = Profiles.buy(player, vehicleId)
		if ok then
			Telemetry.bought(player, `Ride: {v.name}`, `Ride, {v.rarity}`, v.price)
		end
		notice(player, if ok then `Unlocked {v.name}!` else reason or "Can't buy that")
	elseif action == "equip" then
		Profiles.equip(player, vehicleId)
	else
		return
	end
	ShopService.sendProfile(player)
end

local DEBUG_ACTIONS: { [string]: (Player) -> string } = {
	shards100 = function(player)
		Profiles.debugGrant(player, 100)
		return "+100 shards"
	end,
	unlockAll = function(player)
		Profiles.debugUnlockAll(player)
		return "All rides unlocked"
	end,
	unlockRecolors = function(player)
		Profiles.debugUnlockRecolors(player)
		return "All recolors unlocked"
	end,
	unlockFx = function(player)
		Profiles.debugUnlockAllFx(player)
		return "All win animations unlocked"
	end,
	unlockSkins = function(player)
		Profiles.debugUnlockAllSkins(player)
		return "All GUI skins unlocked"
	end,
	xp500 = function(player)
		Profiles.addXp(player, 500)
		return "+500 XP"
	end,
	friend = function(player)
		local n = FriendService.debugPretend(player)
		return `Pretend friends here: {n}`
	end,
	box1 = function(player)
		Profiles.debugGrantBox(player)
		return "+1 loot box: open it in the shop"
	end,
	resetShards = function(player)
		Profiles.debugResetShards(player)
		return "Shards can be picked up again"
	end,
	challengeNext = function(player)
		local p = Profiles.get(player)
		if p then
			Challenges.rollAll(p.challenges, os.time())
			for _, kind in Challenges.KINDS do
				local t = Challenges.track(p.challenges, kind)
				for _, c in Challenges.current(kind, t.period) do
					if not Challenges.isDone(t, c) then
						-- The whole goal, not just what is missing: too much never hurts.
						for _, d in Profiles.bumpChallenge(player, c.stat, c.goal) do
							Remotes.Challenge:FireClient(player, d.kind, d.challenge.desc, d.challenge.reward)
						end
						return `Completed: {c.desc}`
					end
				end
			end
		end
		return "Every challenge is done"
	end,
	achieveNext = function(player)
		local p = Profiles.get(player)
		for _, a in Achievements.LIST do
			if p and not table.find(p.achieved, a.id) then
				local done = Profiles.debugAchieve(player, a.id)
				if done then
					Remotes.Achievement:FireClient(player, done.id)
				end
				return `Unlocked: {a.name}`
			end
		end
		return "Every achievement is unlocked"
	end,
	achieveAll = function(player)
		local n = 0
		for _, a in Achievements.LIST do
			if Profiles.debugAchieve(player, a.id) then
				n += 1
			end
		end
		return `Unlocked {n} achievements`
	end,
	resetAchievements = function(player)
		Profiles.debugResetAchievements(player)
		return "Achievements reset"
	end,
	resetChallenges = function(player)
		Profiles.debugResetChallenges(player)
		return "Challenges start again from zero"
	end,
	streakDay = function(player)
		Profiles.debugStreakDay(player)
		return "Your next ride is a new streak day"
	end,
	resetAll = function(player)
		Profiles.debugResetAll(player)
		return "Profile reset"
	end,
}

local function onDebug(player: Player, action: unknown)
	if not ShopService.isDebugUser(player) then
		return -- not allowed; say nothing
	end
	if throttled(player) or typeof(action) ~= "string" then
		return
	end
	local run = DEBUG_ACTIONS[action]
	if run and Profiles.get(player) then
		notice(player, run(player))
		ShopService.sendProfile(player)
	end
end

function ShopService.start()
	Remotes.Shop.OnServerEvent:Connect(onShop)
	Remotes.Debug.OnServerEvent:Connect(onDebug)
	LegendaryMarket.start()
	Purchases.start(function(player: Player, shards: number, productId: number)
		local pack = ShardPacks.byProduct(productId)
		if pack then
			Telemetry.boughtPack(player, pack.name, pack.robux)
		end
		notice(player, `+{shards} shards! Thank you!`)
		ShopService.sendProfile(player)
	end)
	local function onPlayerAdded(player: Player)
		LegendaryMarket.send(player)
		task.spawn(function()
			Purchases.load(player)
			Telemetry.forgetBalance(player)
			if player.Parent then
				ShopService.sendProfile(player) -- does nothing until the profile is in too
			end
		end)
		Profiles.load(player)
		if player.Parent then
			ShopService.sendProfile(player)
			if Profiles.problem() then
				notice(player, "Progress isn't saving here (see Output)")
			end
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, p in Players:GetPlayers() do
		task.spawn(onPlayerAdded, p)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequest[player] = nil
		StreakReminder.forget(player)
		Profiles.release(player)
		Purchases.forget(player)
	end)
end

return ShopService
