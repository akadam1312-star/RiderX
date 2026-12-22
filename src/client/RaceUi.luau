--!strict
-- Race and duel screens: a RACE button opens a panel to join the race queue or
-- challenge someone in the server to a duel. Shows duel invites, the countdown and the
-- final standings. The server runs the race; this only asks and shows.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hud = require("./Hud")
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local Theme = require("./Theme")
local Types = require(ReplicatedStorage.Shared.Types)
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)

export type Callbacks = {
	onCountdown: (levelId: string) -> (), -- load the race level, wait for GO
	onEnded: () -> (), -- race over (or left): back to normal riding
	onFinished: (name: string, place: number) -> (), -- someone crossed the line
}

local RaceUi = {}

local FONT = Enum.Font.GothamBlack
local hudRef: Hud.Hud = nil :: any
local callbacks: Callbacks = nil :: any
local joinButton: TextButton? = nil
local status: TextLabel? = nil
local list: ScrollingFrame? = nil
local inviteFrame: Frame? = nil
local inviteText: TextLabel? = nil
local inviteFrom: number? = nil
local inviteTime: Frame? = nil -- the bar that runs out with the invite
local waiting: Tween? = nil -- the queue status breathing
local inQueue = false
local racing = false
local countdownToken = 0
local goAt: number? = nil -- os.clock() of this race's GO

local function button(parent: Instance, name: string, text: string, size: UDim2, pos: UDim2, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = color
	b.TextColor3 = Theme.text
	b.Font = FONT
	b.TextScaled = true
	b.Text = text
	b.ZIndex = 7
	b.Parent = parent
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Theme.track
	stroke.Parent = b
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.15, 0)
	pad.PaddingBottom = UDim.new(0.15, 0)
	pad.Parent = b
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.2, 0)
	corner.Parent = b
	b.AutoButtonColor = false
	Motion.centre(b)
	Motion.button(b)
	return b
end

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = Theme.text
	l.Text = text
	l.ZIndex = 7
	l.Parent = parent
	return l
end

local function setStatus(text: string)
	local s = status
	if s then
		s.Text = text
	end
end

local function refreshJoin()
	local b = joinButton
	if b then
		b.Text = if racing then "LEAVE RACE" elseif inQueue then "LEAVE QUEUE" else "JOIN RACE"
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
			local duel = button(
				row,
				"Duel",
				"DUEL",
				UDim2.fromScale(0.3, 0.9),
				UDim2.fromScale(0.68, 0.05),
				Color3.fromRGB(22, 12, 60)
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
	elseif kind == "countdown" then
		inQueue = false
		racing = true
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
		Hud.showNotice(hudRef, `{tostring(d.name)} finished {place}{suffix}`)
	elseif kind == "result" then
		racing = false
		countdownToken += 1
		refreshJoin()
		local lines = {}
		local winner = "RACE OVER"
		if typeof(d.standings) == "table" then
			for i, st in d.standings do
				if typeof(st) == "table" then
					table.insert(lines, formatStanding(st :: Types.RaceStanding))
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
		racing = false
		countdownToken += 1
		refreshJoin()
		setStatus("")
		callbacks.onEnded()
	end
end

function RaceUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud
	callbacks = cb
	local top = Hud.topButton(hud, "RaceButton", "RACE", 2)
	local panel = Hud.panel(hud, "RacePanel")
	panel.Size = UDim2.fromScale(0.4, 0.6)

	label(panel, "RACE", UDim2.fromScale(0.9, 0.08), UDim2.fromScale(0.05, 0.03))
	label(
		panel,
		"Everyone in the race rides the same level at once. First to the finish wins.",
		UDim2.fromScale(0.9, 0.04),
		UDim2.fromScale(0.05, 0.12)
	)
	local join = button(
		panel,
		"Join",
		"JOIN RACE",
		UDim2.fromScale(0.6, 0.09),
		UDim2.fromScale(0.2, 0.18),
		Color3.fromRGB(0, 40, 45)
	)
	join.Activated:Connect(function()
		if racing or inQueue then
			Remotes.Race:FireServer("leave")
		else
			Remotes.Race:FireServer("join")
		end
	end)
	joinButton = join
	status = label(panel, "", UDim2.fromScale(0.9, 0.045), UDim2.fromScale(0.05, 0.29))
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
	invite.BackgroundColor3 = Color3.fromRGB(12, 6, 34)
	invite.Visible = false
	invite.ZIndex = 8
	invite.Parent = hud.gui
	local inviteStroke = Instance.new("UIStroke")
	inviteStroke.Color = Theme.spinBar
	inviteStroke.Thickness = 2
	inviteStroke.Parent = invite
	local inviteCorner = Instance.new("UICorner")
	inviteCorner.CornerRadius = UDim.new(0.08, 0)
	inviteCorner.Parent = invite
	local time = Instance.new("Frame")
	time.Name = "Time"
	time.AnchorPoint = Vector2.new(0.5, 1)
	time.Position = UDim2.fromScale(0.5, 1)
	time.Size = UDim2.new(1, 0, 0, 4)
	time.BackgroundColor3 = Theme.spinBar
	time.BorderSizePixel = 0
	time.ZIndex = 8
	time.Parent = invite
	inviteTime = time
	inviteText = label(invite, "", UDim2.fromScale(0.9, 0.35), UDim2.fromScale(0.05, 0.08))
	local accept = button(
		invite,
		"Accept",
		"ACCEPT",
		UDim2.fromScale(0.4, 0.38),
		UDim2.fromScale(0.07, 0.52),
		Color3.fromRGB(0, 60, 50)
	)
	local decline = button(
		invite,
		"Decline",
		"NO THANKS",
		UDim2.fromScale(0.4, 0.38),
		UDim2.fromScale(0.53, 0.52),
		Color3.fromRGB(50, 10, 25)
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

	top.Activated:Connect(function()
		Hud.togglePanel(hud, panel)
	end)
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

-- Leave the queue or the race (e.g. picking a level from the menu).
function RaceUi.leave()
	if racing or inQueue then
		Remotes.Race:FireServer("leave")
	end
end

return RaceUi
