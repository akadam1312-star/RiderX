--!strict
-- Race and duel screens: RACE on the main menu opens a panel to start or join a race, or
-- challenge someone in the server to a duel. Shows the card that calls everyone on the
-- server to a race, duel invites, the map select
-- (client/MapSelectUi), the countdown and the final standings. The server runs the race; this only asks and shows.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Hud = require("./Hud")
local Look = require("./Look")
local MapSelectUi = require("./MapSelectUi")
local MapVote = require(ReplicatedStorage.Shared.MapVote)
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local Skin = require("./Skin")
local Stars = require(ReplicatedStorage.Shared.Stars)
local Theme = require("./Theme")
local Types = require(ReplicatedStorage.Shared.Types)
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)

export type Callbacks = {
	onSelect: () -> string, -- the map select is up: stop riding. Returns the map to show first
	onPreview: (levelId: string) -> (), -- fly past this map behind the map select
	onCancelled: () -> (), -- called off before GO
	onTested: (levelId: string) -> (), -- the debug menu's map select has settled on a map
	onCountdown: (levelId: string) -> (), -- load the race level, wait for GO
	onEnded: () -> (), -- race over (or left): back to normal riding
	onFinished: (name: string, place: number) -> (), -- someone crossed the line
}

local RaceUi = {}

local INDIGO = Color3.fromRGB(140, 112, 255)
local hudRef: Hud.Hud = nil :: any
local callbacks: Callbacks = nil :: any
local joinButton: TextButton? = nil
local status: TextLabel? = nil
local list: ScrollingFrame? = nil
local inviteFrame: Frame? = nil
local inviteText: TextLabel? = nil
local inviteFrom: number? = nil
local inviteTime: Frame? = nil -- the bar that runs out with the invite
local callFrame: Frame? = nil -- "a race is starting", on everyone's screen
local callTitle: TextLabel? = nil
local callText: TextLabel? = nil
local callTime: Frame? = nil
local callToken = 0
local callIsTest = false
local raceOpen = false -- there's a race to join right now
local answered = false -- joined from the card, so say how it's going on screen
local warned = false -- told that the race is about to start
local waiting: Tween? = nil -- the queue status breathing
local inQueue = false
local racing = false -- from the map select until the result
local beforeGo = false -- racing, but nobody has set off yet
local testToken = 0 -- goes up to call off a test from the debug menu
local countdownToken = 0
local goAt: number? = nil -- os.clock() of this race's GO

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2): TextLabel
	local l = Look.text(parent, "Label", text, size, pos)
	l.TextXAlignment = Enum.TextXAlignment.Center
	l.ZIndex = 7
	return l
end

-- With nothing to report, the line says which races pay.
local function setStatus(text: string)
	local s = status
	if s then
		local R = Config.Race
		s.Text = if text ~= ""
			then text
			else `Server race every {R.autoEvery // 60} min: win with {Stars.text(Stars.MAX)} for {R.rewardShards} shards`
	end
end

local function refreshJoin()
	local b = joinButton
	if b then
		b.Text = if racing then "LEAVE RACE" elseif inQueue then "LEAVE QUEUE" elseif raceOpen then "JOIN RACE" else "START RACE"
	end
	local w, s = waiting, status
	if w and s then
		if inQueue and not Motion.reduced() then
			if w.PlaybackState ~= Enum.PlaybackState.Playing then
				w:Play()
			end
		else
			w:Cancel()
			s.TextTransparency = 0
		end
	end
end

local function hideCall()
	callToken += 1
	callIsTest = false
	local frame = callFrame
	if frame then
		frame.Visible = false
	end
end

-- A race is open to everyone. `from` is who started it (nil: it started by itself), and
-- `startsIn` is nil while it waits for a second rider.
local function showCall(from: string?, seconds: number, startsIn: number?)
	local frame, title, text, bar = callFrame, callTitle, callText, callTime
	if not frame or not title or not text or not bar then
		return
	end
	callToken += 1
	local token = callToken
	title.Text = if from then `{from} started a race!` else "SERVER RACE!"
	local R = Config.Race
	-- Only a race that started by itself pays.
	local extra = if from then "everyone can join" else `win with {Stars.text(Stars.MAX)} for {R.rewardShards} shards`
	text.Text = if startsIn then `Starts in {math.ceil(startsIn)} s  ·  {extra}` else "Everyone can join"
	frame.Visible = true
	Motion.pop(frame, 0.6)
	bar.Size = UDim2.new(1, 0, 0, 4)
	Motion.tween(bar, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 4) })
	if startsIn then
		task.spawn(function()
			for left = math.ceil(startsIn) - 1, 1, -1 do
				task.wait(1)
				if token ~= callToken then
					return
				end
				text.Text = `Starts in {left} s  ·  {extra}`
			end
		end)
	end
	task.delay(seconds, function()
		if token == callToken then
			hideCall()
		end
	end)
end

-- One row per other player in the server, with a DUEL button. `sweep` slides them in.
local function refreshPlayers(sweep: boolean)
	local scroll = list
	if not scroll then
		return
	end
	for _, c in scroll:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local me = Players.LocalPlayer
	local order = 0
	for _, p in Players:GetPlayers() do
		if p ~= me then
			order += 1
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -10, 0, 36)
			row.BackgroundTransparency = 1
			row.LayoutOrder = order
			row.Parent = scroll
			label(row, p.DisplayName, UDim2.fromScale(0.6, 0.8), UDim2.fromScale(0, 0.1)).TextXAlignment =
				Enum.TextXAlignment.Left
			local duel = Look.newButton(
				row,
				"Duel",
				"DUEL",
				UDim2.fromScale(0.3, 0.9),
				UDim2.fromScale(0.68, 0.05),
				INDIGO,
				false
			)
			local id = p.UserId
			duel.Activated:Connect(function()
				Remotes.Race:FireServer("duel", id)
			end)
		end
	end
	if sweep then
		for _, row in scroll:GetChildren() do
			if row:IsA("Frame") then
				for _, item in row:GetChildren() do
					Motion.slideIn(item :: GuiObject, UDim2.fromScale(0.5, 0), UiMotion.stagger((row :: Frame).LayoutOrder, 0.05, 0.4))
				end
			end
		end
	end
	if order == 0 then
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -10, 0, 36)
		row.BackgroundTransparency = 1
		row.Parent = scroll
		label(row, "Nobody else is in this server yet", UDim2.fromScale(1, 0.7), UDim2.fromScale(0, 0.15))
	end
end

local function formatStanding(st: Types.RaceStanding): string
	local time = if st.ticks then Hud.formatTime(st.ticks) else "DNF"
	return `{st.place}. {st.name}  {time}`
end

-- Out of a race that hasn't set off yet.
local function callOff()
	beforeGo = false
	racing = false
	testToken += 1
	countdownToken += 1
	MapSelectUi.close()
	refreshJoin()
end

-- Put the map select up. `onPick` and `onLeave` pass on what you do there.
local function openSelect(
	seconds: number,
	riders: { MapSelectUi.Rider },
	onPick: (string) -> (),
	onLeave: () -> ()
)
	inQueue = false
	raceOpen = false
	answered = false
	racing = true
	beforeGo = true
	goAt = nil
	hideCall()
	countdownToken += 1
	testToken += 1
	refreshJoin()
	setStatus("")
	Hud.closePanels(hudRef)
	Hud.hideMessage(hudRef)
	local frame = inviteFrame
	if frame then
		frame.Visible = false
	end
	inviteFrom = nil
	MapSelectUi.open(hudRef, {
		seconds = seconds,
		riders = riders,
		first = callbacks.onSelect(),
		onPick = onPick,
		onPreview = callbacks.onPreview,
		onLeave = onLeave,
	})
end

local function onState(kind: unknown, data: unknown)
	if typeof(kind) ~= "string" or typeof(data) ~= "table" then
		return
	end
	local d = data :: any
	if kind == "queue" then
		inQueue = true
		local count = tonumber(d.count) or 1
		local startsIn = tonumber(d.startsIn)
		setStatus(if count < 2
			then "Waiting for another racer..."
			else `{count} racers  ·  starting in {startsIn or 0}`)
		hideCall()
		refreshJoin()
		if answered then
			answered = false
			Hud.showNotice(
				hudRef,
				if startsIn then `You're in! The race starts in {startsIn} s` else "You're in! Waiting for another rider"
			)
		elseif count >= 2 and startsIn and startsIn <= 5 then
			-- You may be in the middle of a run, so say it's about to be cut short.
			if not warned then
				warned = true
				Hud.showNotice(hudRef, `The race starts in {startsIn} s`)
			end
		else
			warned = false
		end
	elseif kind == "call" then
		raceOpen = true
		refreshJoin()
		if not racing then
			local seconds = tonumber(d.seconds) or 20
			showCall(if typeof(d.from) == "string" then d.from else nil, seconds, tonumber(d.startsIn))
		end
	elseif kind == "callEnd" then
		raceOpen = false
		answered = false
		hideCall()
		refreshJoin()
	elseif kind == "invite" then
		local frame, text = inviteFrame, inviteText
		if frame and text and typeof(d.fromId) == "number" then
			inviteFrom = d.fromId
			text.Text = `{tostring(d.fromName)} wants to duel you!`
			frame.Visible = true
			Motion.pop(frame, 0.6)
			Motion.wobble(frame, 5)
			local seconds = tonumber(d.seconds) or 30
			local bar = inviteTime
			if bar then
				bar.Size = UDim2.new(1, 0, 0, 4)
				Motion.tween(bar, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 4) })
			end
			local myInvite = d.fromId
			task.delay(seconds, function()
				if inviteFrom == myInvite then
					frame.Visible = false
					inviteFrom = nil
				end
			end)
		end
	elseif kind == "select" then
		local seconds = tonumber(d.seconds)
		if typeof(d.riders) == "table" and seconds then
			openSelect(seconds, d.riders, function(id)
				Remotes.Race:FireServer("pick", id)
			end, function()
				Remotes.Race:FireServer("leave")
			end)
		end
	elseif kind == "picks" then
		local picks: { [number]: string } = {}
		if typeof(d.picks) == "table" then
			for _, p in d.picks do
				picks[p.id] = p.levelId
			end
		end
		MapSelectUi.setPicks(picks)
	elseif kind == "chosen" then
		if typeof(d.levelId) == "string" then
			MapSelectUi.reveal(d.levelId, d.why, tonumber(d.seconds) or 2)
		end
	elseif kind == "countdown" then
		inQueue = false
		racing = true
		beforeGo = true
		MapSelectUi.close()
		refreshJoin()
		Hud.closePanels(hudRef)
		local frame = inviteFrame
		if frame then
			frame.Visible = false
		end
		if typeof(d.levelId) ~= "string" then
			return
		end
		callbacks.onCountdown(d.levelId)
		local riders = if typeof(d.riders) == "table" then table.concat(d.riders, "  vs  ") else ""
		local title = if d.duel then "DUEL" else "RACE"
		countdownToken += 1
		local token = countdownToken
		local seconds = tonumber(d.seconds) or 3
		goAt = os.clock() + seconds
		task.spawn(function()
			for n = math.floor(seconds), 1, -1 do
				if token ~= countdownToken then
					return
				end
				Hud.showMessage(hudRef, tostring(n), `{title}  ·  {tostring(d.levelName)}  ·  {riders}`)
				task.wait(1)
			end
			if token == countdownToken then
				beforeGo = false
				Hud.showMessage(hudRef, "GO!", "", "win")
				task.wait(0.6)
				if token == countdownToken then
					Hud.hideMessage(hudRef)
				end
			end
		end)
	elseif kind == "finished" then
		local place = tonumber(d.place) or 0
		callbacks.onFinished(tostring(d.name), place)
		local suffix = if place == 1 then "st" elseif place == 2 then "nd" elseif place == 3 then "rd" else "th"
		-- `note` is for the winner: what the win paid.
		Hud.showNotice(
			hudRef,
			if typeof(d.note) == "string" then d.note else `{tostring(d.name)} finished {place}{suffix}`
		)
	elseif kind == "result" then
		racing = false
		beforeGo = false
		countdownToken += 1
		refreshJoin()
		local lines = {}
		local winner = "RACE OVER"
		local bonus = tonumber(d.bonus) or 0
		if typeof(d.standings) == "table" then
			for i, st in d.standings do
				if typeof(st) == "table" then
					local line = formatStanding(st :: Types.RaceStanding)
					table.insert(lines, if i == 1 and bonus > 0 then `{line}  +{bonus} shards` else line)
					if i == 1 and st.ticks then
						winner = `{string.upper(tostring(st.name))} WINS`
					end
				end
			end
		end
		callbacks.onEnded()
		Hud.showMessage(hudRef, winner, table.concat(lines, "     "), "win")
	elseif kind == "left" then
		inQueue = false
		answered = false
		warned = false
		racing = false
		countdownToken += 1
		refreshJoin()
		setStatus("")
		MapSelectUi.close()
		if beforeGo then
			beforeGo = false
			callbacks.onCancelled()
		else
			callbacks.onEnded()
		end
		if typeof(d.notice) == "string" then
			Hud.showNotice(hudRef, d.notice)
		end
	end
end

function RaceUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud
	callbacks = cb
	local panel = Hud.panel(hud, "RacePanel")
	panel.Size = UDim2.fromScale(0.4, 0.6)

	Look.header(panel, 0.245, 0.17)
	Look.text(panel, "Title", "RACE", UDim2.fromScale(0.9, 0.08), UDim2.fromScale(0.05, 0.022)).FontFace = Look.TITLE
	Look.quiet(
		panel,
		"Pitch",
		"The whole server is called to join, and you all vote on the map. First to the finish wins.",
		UDim2.fromScale(0.9, 0.04),
		UDim2.fromScale(0.05, 0.115),
		Look.SUB
	)
	local join, joinEdge = Look.newButton(
		panel,
		"Join",
		"START RACE",
		UDim2.fromScale(0.6, 0.09),
		UDim2.fromScale(0.2, 0.195),
		Skin.colors().outline,
		true
	)
	Skin.bind(function(colors)
		Look.paint(join, colors.outline, true)
		joinEdge.Color = colors.bright
	end)
	join.Activated:Connect(function()
		if racing or inQueue then
			Remotes.Race:FireServer("leave")
		else
			Remotes.Race:FireServer("join")
		end
	end)
	joinButton = join
	status = label(panel, "", UDim2.fromScale(0.9, 0.045), UDim2.fromScale(0.05, 0.305))
	setStatus("")
	label(panel, "DUEL SOMEONE", UDim2.fromScale(0.9, 0.05), UDim2.fromScale(0.05, 0.37))
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.fromScale(0.9, 0.52)
	scroll.Position = UDim2.fromScale(0.05, 0.44)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ZIndex = 6
	scroll.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	list = scroll
	waiting = Motion.loop(status :: TextLabel, 0.7, { TextTransparency = 0.5 })

	-- Duel invite box (outside the panel, so it shows while riding).
	local invite = Instance.new("Frame")
	invite.Name = "DuelInvite"
	invite.Size = UDim2.fromScale(0.3, 0.12)
	invite.Position = UDim2.fromScale(0.5, 0.62)
	invite.AnchorPoint = Vector2.new(0.5, 0.5)
	invite.BackgroundColor3 = Color3.fromRGB(38, 29, 78)
	invite.Visible = false
	invite.ZIndex = 8
	invite.Parent = hud.gui
	Look.card(invite, INDIGO, 0.14)
	Look.drop(invite, 24, 6)
	Look.halo(invite, INDIGO, 22).Transparency = 0.6
	local time = Instance.new("Frame")
	time.Name = "Time"
	time.AnchorPoint = Vector2.new(0.5, 1)
	time.Position = UDim2.fromScale(0.5, 1)
	time.Size = UDim2.new(1, 0, 0, 4)
	time.BackgroundColor3 = INDIGO
	time.BorderSizePixel = 0
	time.ZIndex = 8
	time.Parent = invite
	inviteTime = time
	inviteText = label(invite, "", UDim2.fromScale(0.9, 0.35), UDim2.fromScale(0.05, 0.08))
	local accept = Look.newButton(
		invite,
		"Accept",
		"ACCEPT",
		UDim2.fromScale(0.4, 0.38),
		UDim2.fromScale(0.07, 0.52),
		Theme.giver,
		true
	)
	local decline = Look.newButton(
		invite,
		"Decline",
		"NO THANKS",
		UDim2.fromScale(0.4, 0.38),
		UDim2.fromScale(0.53, 0.52),
		Theme.hazardMoving,
		false
	)
	local function answer(action: string)
		local from = inviteFrom
		invite.Visible = false
		inviteFrom = nil
		if from then
			Remotes.Race:FireServer(action, from)
		end
	end
	accept.Activated:Connect(function()
		answer("accept")
	end)
	decline.Activated:Connect(function()
		answer("decline")
	end)
	inviteFrame = invite

	-- The call to a race. High up, clear of the bike and of a duel invite, and in the gap
	-- between the two columns of the main menu.
	local call = Instance.new("Frame")
	call.Name = "RaceCall"
	call.Size = UDim2.fromScale(0.33, 0.19)
	call.Position = UDim2.fromScale(0.535, 0.33)
	call.AnchorPoint = Vector2.new(0.5, 0.5)
	call.BackgroundColor3 = Look.CARD
	call.Visible = false
	call.ZIndex = 8
	call.Parent = hud.gui
	Look.card(call, Theme.giver, 0.14)
	Look.drop(call, 24, 6)
	Look.halo(call, Theme.giver, 22).Transparency = 0.6
	local callBar = Instance.new("Frame")
	callBar.Name = "Time"
	callBar.AnchorPoint = Vector2.new(0.5, 1)
	callBar.Position = UDim2.fromScale(0.5, 1)
	callBar.Size = UDim2.new(1, 0, 0, 4)
	callBar.BackgroundColor3 = Theme.giver
	callBar.BorderSizePixel = 0
	callBar.ZIndex = 8
	callBar.Parent = call
	callTime = callBar
	local heading = label(call, "", UDim2.fromScale(0.9, 0.23), UDim2.fromScale(0.05, 0.07))
	heading.FontFace = Look.NAME
	callTitle = heading
	callText = label(call, "", UDim2.fromScale(0.9, 0.15), UDim2.fromScale(0.05, 0.32))
	local joinCall =
		Look.newButton(call, "Join", "JOIN", UDim2.fromScale(0.42, 0.38), UDim2.fromScale(0.06, 0.52), Theme.giver, true)
	local skipCall =
		Look.newButton(call, "Skip", "NOT NOW", UDim2.fromScale(0.42, 0.38), UDim2.fromScale(0.52, 0.52), Look.STEEL, false)
	joinCall.Activated:Connect(function()
		if callIsTest then
			hideCall()
			Hud.showNotice(hudRef, "You're in! (just a test)")
			return
		end
		hideCall()
		answered = true
		Remotes.Race:FireServer("join")
	end)
	skipCall.Activated:Connect(hideCall)
	callFrame = call

	-- Also opened from the main menu, so fill the list whenever it shows.
	Hud.onPanelOpen(panel, function()
		refreshPlayers(true)
	end)
	Players.PlayerAdded:Connect(function()
		refreshPlayers(false)
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(refreshPlayers, false)
	end)
	Remotes.RaceState.OnClientEvent:Connect(onState)
end

-- True while in a race (from the countdown until the result).
function RaceUi.isRacing(): boolean
	return racing
end

-- When this race's GO was (nil outside a race), for the race clock.
function RaceUi.goTime(): number?
	return if racing then goAt else nil
end

-- Leave the race (e.g. picking a level from the menu). You stay in the queue, so you can
-- ride while you wait for others.
function RaceUi.leave()
	if racing then
		Remotes.Race:FireServer("leave")
	end
	if beforeGo then
		callOff() -- whoever called this knows where to go next, so don't wait for the server
	end
end

-- Debug menu: the card that calls everyone to a race, on its own.
function RaceUi.testCall()
	if not racing then
		showCall(nil, Config.Race.callTime, Config.Race.autoWait)
		callIsTest = true
	end
end

-- Debug menu: the map select on its own, against a made-up rider. No server, no race: it
-- just plays the map afterwards.
function RaceUi.testSelect()
	local me = Players.LocalPlayer
	if not me or racing or inQueue then
		return
	end
	local rng = Random.new()
	local mine: string? = nil
	local theirs: string? = nil
	local rival = -1
	local seconds = Config.Race.selectTime
	openSelect(seconds, { { id = me.UserId, name = me.DisplayName }, { id = rival, name = "Test rider" } }, function(id)
		mine = id
	end, function()
		callOff()
		callbacks.onCancelled()
	end)
	local token = testToken
	local function at(delay: number, fn: () -> ())
		task.delay(delay, function()
			if token == testToken then
				fn()
			end
		end)
	end
	at(rng:NextNumber(1.5, seconds - 1), function()
		theirs = MapVote.MAPS[rng:NextInteger(1, #MapVote.MAPS)]
		MapSelectUi.setPicks({ [rival] = theirs :: string })
	end)
	at(seconds, function()
		local picks, byId = {}, {}
		if mine then
			table.insert(picks, mine)
			byId[me.UserId] = mine
		end
		if theirs then
			table.insert(picks, theirs)
			byId[rival] = theirs
		end
		local levelId, why = MapVote.decide(picks, 2, function(n)
			return rng:NextInteger(1, n)
		end)
		MapSelectUi.setPicks(byId)
		MapSelectUi.reveal(levelId, why, Config.Race.revealTime)
		at(Config.Race.revealTime, function()
			callOff()
			callbacks.onTested(levelId)
		end)
	end)
end

return RaceUi
