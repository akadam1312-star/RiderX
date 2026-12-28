--!strict
-- What the owner of the game sees of spectating: the SPECTATE button (while riding, and as
-- a card on the main menu) and, while watching, a bar with the rider's name and arrows to
-- the next one. Nobody else ever gets them, and the server refuses anyone else anyway
-- (server/SpectateService). Watching itself is in RunController.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Skin = require("./Skin")

export type Callbacks = {
	watch: (Player) -> (),
	stop: () -> (),
}

local SpectateUi = {}

SpectateUi.BUTTON = "SpectateButton"

local BAR_HOME = UDim2.fromScale(0.5, 0.835)

local allowed = false
local watching: number? = nil -- user id
local hudRef: Hud.Hud
local callbacks: Callbacks
local button: TextButton
local bar: Frame
local nameLabel: TextLabel
local countLabel: TextLabel

-- Everyone else on the server, always in the same order.
local function others(): { Player }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= Players.LocalPlayer then
			table.insert(list, p)
		end
	end
	table.sort(list, function(a: Player, b: Player): boolean
		return a.UserId < b.UserId
	end)
	return list
end

local function refresh()
	local id = watching
	if not id then
		return
	end
	local list = others()
	for i, p in list do
		if p.UserId == id then
			nameLabel.Text = p.DisplayName
			countLabel.Text = `WATCHING {i} OF {#list}`
		end
	end
end

local function step(by: number)
	local list = others()
	if #list == 0 then
		return
	end
	local at = if by > 0 then 0 else 1
	for i, p in list do
		if p.UserId == watching then
			at = i
		end
	end
	local nextOne = list[(at - 1 + by) % #list + 1]
	if nextOne.UserId ~= watching then
		callbacks.watch(nextOne)
	end
end

-- Watch the first player there is.
function SpectateUi.begin()
	if not allowed then
		return
	end
	local list = others()
	if #list == 0 then
		Hud.showNotice(hudRef, "Nobody else is on this server")
		return
	end
	callbacks.watch(list[1])
end

function SpectateUi.isAllowed(): boolean
	return allowed
end

function SpectateUi.setAllowed()
	allowed = true
end

local function placeBar()
	bar.Visible = watching ~= nil and not Hud.isRecording(hudRef)
end

-- Show who is being watched, or nil to put it all away.
function SpectateUi.show(userId: number?)
	local was = watching
	watching = userId
	button.Text = if userId then "STOP" else "SPECTATE"
	placeBar()
	refresh()
	if userId and not was then
		Motion.slideIn(bar, UDim2.fromScale(0, 0.1))
	elseif userId and userId ~= was then
		Motion.pop(nameLabel, 1.2)
	end
end

function SpectateUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud
	callbacks = cb
	button = Hud.topButton(hud, SpectateUi.BUTTON, "SPECTATE")
	button.Visible = false
	button.Activated:Connect(function()
		if watching then
			cb.stop()
		else
			SpectateUi.begin()
		end
	end)

	local f = Instance.new("Frame")
	f.Name = "SpectateBar"
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromScale(0.34, 0.085)
	f.Position = BAR_HOME
	f.BackgroundColor3 = Look.CARD
	f.Visible = false
	f.ZIndex = 5
	f.Parent = hud.gui
	bar = f
	local edge, light = Look.card(f, Skin.colors().outline, 0.2)
	light.BackgroundTransparency = 0.85
	countLabel = Look.quiet(f, "Count", "", UDim2.fromScale(0.6, 0.26), UDim2.fromScale(0.2, 0.12), Look.SUB)
	nameLabel = Look.text(f, "Rider", "", UDim2.fromScale(0.6, 0.46), UDim2.fromScale(0.2, 0.42))
	countLabel.TextXAlignment = Enum.TextXAlignment.Center
	nameLabel.TextXAlignment = Enum.TextXAlignment.Center
	local size = UDim2.fromScale(0.15, 0.7)
	local back = Look.newButton(f, "Previous", "<", size, UDim2.fromScale(0.03, 0.15), Skin.colors().outline, true)
	local on = Look.newButton(f, "Next", ">", size, UDim2.fromScale(0.82, 0.15), Skin.colors().outline, true)
	back.Activated:Connect(function()
		step(-1)
	end)
	on.Activated:Connect(function()
		step(1)
	end)
	Skin.bind(function(colors)
		edge.Color = colors.outline
		light.BackgroundColor3 = colors.outline
		Look.paint(back, colors.outline, true)
		Look.paint(on, colors.outline, true)
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not watching then
			return
		end
		if input.KeyCode == Enum.KeyCode.Left or input.KeyCode == Enum.KeyCode.DPadLeft then
			step(-1)
		elseif input.KeyCode == Enum.KeyCode.Right or input.KeyCode == Enum.KeyCode.DPadRight then
			step(1)
		end
	end)
	hud.gui:GetAttributeChangedSignal("Recording"):Connect(placeBar)
	Players.PlayerAdded:Connect(refresh)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh) -- once they're off the list
	end)
end

return SpectateUi
