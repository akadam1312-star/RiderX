--!strict
-- The lower part of the RACE panel: everyone you can duel, your record against each of
-- them, and INVITE FRIENDS for people who aren't in this server. Players you've duelled
-- before stay listed when they're away.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Friends = require(ReplicatedStorage.Shared.Friends)
local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Remotes = require("./Remotes")
local Rivals = require(ReplicatedStorage.Shared.Rivals)
local Theme = require("./Theme")
local UiMotion = require(ReplicatedStorage.Shared.UiMotion)

local DuelUi = {}

local INDIGO = Color3.fromRGB(140, 112, 255)
local ROW_HEIGHT = 36
local NUMBER_WIDTH = 0.11
local COLUMNS = { -- the record, one number each
	{ title = "PLAYED", x = 0.39 },
	{ title = "WON", x = 0.5 },
	{ title = "LOST", x = 0.61 },
}

local hudRef: Hud.Hud = nil :: any
local panelRef: Frame = nil :: any
local list: ScrollingFrame = nil :: any
local records: { Rivals.Row } = {}
local asking = false -- waiting for Roblox to say whether you can invite

local function number(parent: Instance, text: string, x: number, color: Color3): TextLabel
	local l = Look.text(parent, "Number", text, UDim2.fromScale(NUMBER_WIDTH, 0.62), UDim2.fromScale(x, 0.19), color)
	l.TextXAlignment = Enum.TextXAlignment.Center
	return l
end

local function newRow(order: number): Frame
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.Size = UDim2.new(1, -10, 0, ROW_HEIGHT)
	row.BackgroundTransparency = 1
	row.LayoutOrder = order
	row.ZIndex = 6
	row.Parent = list
	return row
end

local function playerRow(order: number, name: string, record: Rivals.Row?, duelId: number?)
	local row = newRow(order)
	local here = duelId ~= nil
	local l = Look.text(
		row,
		"Name",
		name,
		UDim2.fromScale(0.37, 0.7),
		UDim2.fromScale(0, 0.15),
		if here then Theme.text else Look.SUB
	)
	l.TextTruncate = Enum.TextTruncate.AtEnd
	if record then
		number(row, tostring(record.played), COLUMNS[1].x, Look.SUB)
		number(row, tostring(record.won), COLUMNS[2].x, if here then Theme.text else Look.SUB)
		number(row, tostring(record.lost), COLUMNS[3].x, if here then Theme.text else Look.SUB)
	end
	if duelId then
		local duel =
			Look.newButton(row, "Duel", "DUEL", UDim2.fromScale(0.25, 0.9), UDim2.fromScale(0.74, 0.05), INDIGO, false)
		duel.Activated:Connect(function()
			Remotes.Race:FireServer("duel", duelId)
		end)
	end
end

-- `sweep` slides the rows in.
local function refresh(sweep: boolean)
	if not Hud.isPanelOpen(panelRef) then
		return -- drawn when it opens
	end
	for _, c in list:GetChildren() do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local byId: { [number]: Rivals.Row } = {}
	for _, r in records do
		byId[r.id] = r
	end
	local order = 0
	local here: { [number]: boolean } = {}
	for _, p in Players:GetPlayers() do
		if p ~= Players.LocalPlayer then
			order += 1
			here[p.UserId] = true
			playerRow(order, p.DisplayName, byId[p.UserId], p.UserId)
		end
	end
	if order == 0 then
		order += 1
		local l = Look.quiet(
			newRow(order),
			"Empty",
			"Nobody else is in this server yet",
			UDim2.fromScale(1, 0.6),
			UDim2.fromScale(0, 0.2),
			Look.SUB
		)
		l.TextXAlignment = Enum.TextXAlignment.Center
	end
	for _, r in records do
		if not here[r.id] then
			order += 1
			playerRow(order, r.name, r, nil)
		end
	end
	if sweep then
		for _, row in list:GetChildren() do
			if row:IsA("Frame") then
				local wait = UiMotion.stagger((row :: Frame).LayoutOrder, 0.05, 0.4)
				for _, item in row:GetChildren() do
					Motion.slideIn(item :: GuiObject, UDim2.fromScale(0.5, 0), wait)
				end
			end
		end
	end
end

-- Roblox's own friend picker. A friend who joins from it challenges you (server/DuelService).
local function inviteFriends()
	local me = Players.LocalPlayer
	if asking or not me then
		return
	end
	asking = true
	local ok, can = pcall(function(): boolean
		return SocialService:CanSendGameInviteAsync(me)
	end)
	asking = false
	if not ok or not can then
		Hud.showNotice(hudRef, "You can't send invites right now")
		return
	end
	local options = Instance.new("ExperienceInviteOptions")
	options.PromptMessage = "Invite friends to a duel"
	options.LaunchData = Rivals.inviteData(me.UserId)
	pcall(function()
		SocialService:PromptGameInvite(me, options)
	end)
end

function DuelUi.build(hud: Hud.Hud, panel: Frame)
	hudRef = hud
	panelRef = panel
	Look.text(panel, "DuelTitle", "DUEL SOMEONE", UDim2.fromScale(0.45, 0.05), UDim2.fromScale(0.05, 0.38))
	local invite = Look.newButton(
		panel,
		"InviteFriends",
		`INVITE FRIENDS  {Friends.bonusText(1)}`,
		UDim2.fromScale(0.36, 0.07),
		UDim2.fromScale(0.59, 0.37),
		INDIGO,
		true
	)
	invite.Activated:Connect(inviteFriends)

	-- As wide as a row (the list leaves 10 px for its scroll bar), so the titles line up.
	local head = Instance.new("Frame")
	head.Name = "Columns"
	head.Size = UDim2.new(0.9, -10, 0.035, 0)
	head.Position = UDim2.fromScale(0.05, 0.46)
	head.BackgroundTransparency = 1
	head.ZIndex = 6
	head.Parent = panel
	for _, c in COLUMNS do
		local l =
			Look.quiet(head, c.title, c.title, UDim2.fromScale(NUMBER_WIDTH, 1), UDim2.fromScale(c.x, 0), Look.SUB)
		l.TextXAlignment = Enum.TextXAlignment.Center
	end

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Players"
	scroll.Size = UDim2.fromScale(0.9, 0.46)
	scroll.Position = UDim2.fromScale(0.05, 0.505)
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

	Hud.onPanelOpen(panel, function()
		refresh(true)
	end)
	Players.PlayerAdded:Connect(function()
		refresh(false)
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh, false)
	end)
	Remotes.Duels.OnClientEvent:Connect(function(rows: unknown)
		if typeof(rows) == "table" then
			records = rows :: { Rivals.Row }
			refresh(false)
		end
	end)
	Remotes.Duels:FireServer()
end

return DuelUi
