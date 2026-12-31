--!strict
-- Tells the server which buttons are pressed, for the owner's player lookup (server/
-- PlayerLogs): the screen, the words on the button and the card it's on, like
-- "Shop: BUY 60 (VORTEX)". Only buttons in this game, never what anyone types, and never
-- another player's name.

local Players = game:GetService("Players")

local Device = require("./Device")
local Remotes = require("./Remotes")

local ClickLog = {}

local SEND_EVERY = 2 -- seconds
local BATCH = 25 -- the server takes no more in one go
-- Pressed all the time while riding, or not a button to the player's eye.
local LEFT_OUT = { PhaseButton = true, FilmCorner = true }
local OWN = { LookupPanel = true, FilmPanel = true, DebugPanel = true }
local TITLES = { "Name", "Title" } -- what the label that says what a card is gets called

local waiting: { string } = {}
local sending = false

local function isLabel(d: Instance?): boolean
	return d ~= nil and (d:IsA("TextLabel") or d:IsA("TextButton")) and string.find((d :: any).Text, "%w") ~= nil
end

local function titleIn(parent: Instance, deep: boolean): string?
	for _, name in TITLES do
		local l = parent:FindFirstChild(name, deep)
		if isLabel(l) then
			return (l :: any).Text
		end
	end
	return nil
end

local function firstWords(b: GuiButton): string?
	for _, d in b:GetDescendants() do
		-- Not the "03" that numbers the buttons of the main menu.
		if isLabel(d) and (d :: TextLabel).Visible and string.find((d :: TextLabel).Text, "%a") then
			return (d :: TextLabel).Text
		end
	end
	return nil
end

-- What to call a button, or nil if it isn't logged.
function ClickLog.describe(b: GuiButton): string?
	if LEFT_OUT[b.Name] then
		return nil
	end
	local words = if isLabel(b) then (b :: TextButton).Text else titleIn(b, true) or firstWords(b)
	local card: string? = nil
	local screen: string? = nil
	local at: Instance? = b.Parent
	while at and not at:IsA("LayerCollector") do
		if at:GetAttribute("Panel") then
			if OWN[at.Name] then
				return nil
			end
			screen = string.gsub(at.Name, "Panel$", "")
			break
		end
		card = card or titleIn(at, false)
		at = at.Parent
	end
	local text: string = (words or card or b.Name) :: any
	if card and card ~= text then
		text = `{text} ({card})`
	end
	for _, p in Players:GetPlayers() do
		for _, name in { p.DisplayName, p.Name } do
			local from, to = string.find(string.lower(text), string.lower(name), 1, true)
			if from and to and #name >= 3 then
				text = `{string.sub(text, 1, from - 1)}a player{string.sub(text, to + 1)}`
			end
		end
	end
	return if screen then `{screen}: {text}` else text
end

local function send()
	sending = false
	if #waiting > 0 then
		local kind = if Device.isPad() then "pad" elseif Device.isTouch() then "touch" else "mouse"
		Remotes.Clicks:FireServer(kind, waiting)
		waiting = {}
	end
end

local function watch(d: Instance)
	if not d:IsA("GuiButton") then
		return
	end
	local b = d :: GuiButton
	-- On the way down: by the time it counts as a press, the button may say something else.
	local said: string? = nil
	local saidAt = 0
	b.MouseButton1Down:Connect(function()
		said = ClickLog.describe(b)
		saidAt = os.clock()
	end)
	b.Activated:Connect(function()
		local text = if said and os.clock() - saidAt < 1 then said else ClickLog.describe(b)
		said = nil
		if text and #waiting < BATCH then
			table.insert(waiting, text)
			if not sending then
				sending = true
				task.delay(SEND_EVERY, send)
			end
		end
	end)
end

function ClickLog.start(gui: Instance)
	gui.DescendantAdded:Connect(watch)
	for _, d in gui:GetDescendants() do
		watch(d)
	end
end

return ClickLog
