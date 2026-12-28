--!strict
-- The moving picture (shared/LessonArt) on a card that suggests what to ride next: TRY
-- INFINITE and the one that points at your next level. Only drawn while the card is up.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Device = require("./Device")
local Graphics = require("./Graphics")
local LessonArt = require(ReplicatedStorage.Shared.LessonArt)
local Look = require("./Look")
local Motion = require("./Motion")
local PhaseBar = require("./PhaseBar")
local Skin = require("./Skin")

local CardPicture = {}

local LOW_EVERY = 1 / 15 -- with low graphics, seconds from one drawing to the next
local WIDTH = 0.92 -- of the card

-- Put `picture` (a name in shared/LessonArt) on the panel `p`.
function CardPicture.build(p: Frame, picture: string)
	local box = Instance.new("Frame")
	box.Name = "Picture"
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.Position = UDim2.fromScale(0.5, 0.255)
	box.Size = UDim2.fromScale(WIDTH, 0.33)
	box.BackgroundColor3 = Look.CARD
	box.ClipsDescendants = true
	box.ZIndex = 6
	box.Parent = p
	local edge, light = Look.card(box, Skin.colors().outline, 0.12)
	light.BackgroundTransparency = 0.75
	Skin.bind(function(colors)
		edge.Color = colors.outline
		light.BackgroundColor3 = colors.outline
	end)

	local sheet = LessonArt.sheet(false)
	Device.bind(function()
		sheet.touch, sheet.pad = Device.isTouch(), Device.padKeys()
	end)
	local paper = Instance.new("Frame")
	paper.Name = "Paper"
	paper.AnchorPoint = Vector2.new(0.5, 0.5)
	paper.Position = UDim2.fromScale(0.5, 0.5)
	paper.Size = UDim2.fromScale(1, 1)
	paper.BackgroundTransparency = 1
	paper.ZIndex = 7
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = LessonArt.W / LessonArt.H
	ratio.Parent = paper
	paper.Parent = box

	local cells: { PhaseBar.Cell } = {}
	local function draw(t: number)
		local scale = paper.AbsoluteSize.X / LessonArt.W
		if scale <= 0 then
			return -- not laid out yet
		end
		LessonArt.paint(sheet, picture, Skin.id(), t, Motion.reduced())
		-- The picture is in sheet pixels; bring it to the size of the card.
		for i = 1, sheet.canvas.count do
			local s = sheet.canvas.shapes[i]
			s.x *= scale
			s.y *= scale
			s.w *= scale
			s.h *= scale
			s.round *= scale
			s.ring *= scale
		end
		PhaseBar.show(paper, sheet.canvas, cells)
	end

	local drawing: RBXScriptConnection? = nil
	local t, drawnAt = 0, -math.huge
	local function follow()
		if p.Visible and not drawing then
			drawing = RunService.RenderStepped:Connect(function(dt: number)
				t += dt
				if not Graphics.isLow() or t - drawnAt >= LOW_EVERY then
					drawnAt = t
					draw(t)
				end
			end)
		elseif not p.Visible and drawing then
			drawing:Disconnect()
			drawing = nil
		end
	end
	p:GetPropertyChangedSignal("Visible"):Connect(follow)
	follow()
end

return CardPicture
