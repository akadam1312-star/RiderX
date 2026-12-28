--!strict
-- What's on screen while a rider shows a stuck player the way (shared/Guide): a title, how
-- to skip it, and a tag over the rider that says what to press at that moment. The ride
-- itself is drawn by RunController with the ghost.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Guide = require(ReplicatedStorage.Shared.Guide)
local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Skin = require("./Skin")
local Theme = require("./Theme")

local GuideView = {}

local TAG_HEIGHT = 0.075 -- of the screen
local TAG_WIDE = 3.4 -- times its height
local ABOVE = 4.6 -- studs over the rider

type Parts = { hud: Hud.Hud, holder: Frame, title: TextLabel, tag: TextButton, edge: UIStroke }

local parts: Parts? = nil
local shown: Guide.Press? = nil

local function draw(p: Parts, press: Guide.Press)
	local colors = Skin.colors()
	p.tag.Text = if press == "hold"
		then "HOLD"
		elseif press == "letgo" then "LET GO"
		elseif p.hud.isTouch then "TAP PHASE"
		else "SPACE"
	-- Bright while there's something to press.
	local color = if press == "phase" then Theme.giver elseif press == "hold" then colors.outline else Look.SUB
	Look.paint(p.tag, color, press ~= "letgo")
	p.edge.Color = if press == "hold" then colors.bright else color
end

local function build(hud: Hud.Hud): Parts
	local holder = Instance.new("Frame")
	holder.Name = "Guide"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.ZIndex = 3 -- over the HUD, under the panels
	holder.Visible = false
	holder.Parent = hud.gui
	local title = Look.text(holder, "Title", "HERE'S HOW", UDim2.fromScale(0.5, 0.075), UDim2.fromScale(0.25, 0.17))
	title.FontFace = Look.TITLE
	title.TextXAlignment = Enum.TextXAlignment.Center
	local word = if UserInputService.TouchEnabled then "Tap" else "Click"
	local skip = Look.quiet(holder, "Skip", `{word} to skip`, UDim2.fromScale(0.3, 0.036), UDim2.fromScale(0.35, 0.255), Look.SUB)
	skip.TextXAlignment = Enum.TextXAlignment.Center
	local tag, edge = Look.newButton(holder, "Press", "", UDim2.fromOffset(100, 30), UDim2.new(), Skin.colors().outline, true)
	tag.Active = false -- only a sign: presses on it go to the game
	tag.Interactable = false
	return { hud = hud, holder = holder, title = title, tag = tag, edge = edge }
end

function GuideView.open(hud: Hud.Hud)
	local p = parts or build(hud)
	parts = p
	shown = nil
	p.holder.Visible = true
	Motion.pop(p.title, 1.4)
end

function GuideView.close()
	local p = parts
	if p then
		p.holder.Visible = false
	end
end

-- `x`, `y`: the rider in the world.
function GuideView.update(x: number, y: number, press: Guide.Press)
	local p = parts
	if not p then
		return
	end
	if press ~= shown then
		shown = press
		draw(p, press)
		Motion.pop(p.tag, 1.25)
	end
	local camera = workspace.CurrentCamera
	local screen = camera:WorldToViewportPoint(Vector3.new(x, y + ABOVE, 0))
	local size = p.hud.gui.AbsoluteSize
	local height = size.Y * TAG_HEIGHT
	p.tag.Size = UDim2.fromOffset(height * TAG_WIDE, height)
	-- Never up into the title.
	p.tag.Position = UDim2.fromOffset(screen.X, math.clamp(screen.Y - height / 2, size.Y * 0.36, size.Y * 0.9))
end

return GuideView
