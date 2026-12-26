--!strict
-- The TRY INFINITE card: shown once, after a level, to players who have never ridden
-- infinite mode (shared/InfiniteOffer says who and what for). RunController opens it in
-- place of going on to the next level. PLAY NOW starts an infinite run, LATER goes on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GlassFx = require("./GlassFx")
local Graphics = require("./Graphics")
local Hud = require("./Hud")
local InfiniteOffer = require(ReplicatedStorage.Shared.InfiniteOffer)
local LessonArt = require(ReplicatedStorage.Shared.LessonArt)
local Look = require("./Look")
local Motion = require("./Motion")
local PhaseBar = require("./PhaseBar")
local Skin = require("./Skin")
local Theme = require("./Theme")

local InfiniteOfferUi = {}

export type Callbacks = {
	play: () -> (),
	later: () -> (),
}

local PICTURE = "endless"
local LOW_EVERY = 1 / 15 -- with low graphics, seconds from one drawing to the next
local WIDTH, HEIGHT = 0.52, 0.76 -- of the screen
local PICTURE_WIDTH = 0.92 -- of the card
local SETTLE = 0.4 -- seconds before the buttons work, so a tap meant to go on can't hit one

local hudRef: Hud.Hud? = nil
local panel: Frame? = nil
local kicker: TextLabel? = nil
local openedAt = 0

local function centred(parent: Instance, name: string, value: string, size: UDim2, y: number, color: Color3?): TextLabel
	local l = Look.text(parent, name, value, size, UDim2.fromScale((1 - size.X.Scale) / 2, y), color)
	l.TextXAlignment = Enum.TextXAlignment.Center
	return l
end

function InfiniteOfferUi.isOpen(): boolean
	local p = panel
	return p ~= nil and Hud.isPanelOpen(p)
end

function InfiniteOfferUi.close()
	local hud = hudRef
	if hud and InfiniteOfferUi.isOpen() then
		Hud.closePanels(hud)
	end
end

-- `done`: the level just finished, like "LEVEL 1".
function InfiniteOfferUi.open(done: string)
	local hud, p, k = hudRef, panel, kicker
	if hud and p and k then
		k.Text = `{done} COMPLETE!`
		openedAt = os.clock()
		Hud.openPanel(hud, p)
	end
end

-- The moving picture, drawn while the card is up.
local function buildPicture(p: Frame)
	local box = Instance.new("Frame")
	box.Name = "Picture"
	box.AnchorPoint = Vector2.new(0.5, 0)
	box.Position = UDim2.fromScale(0.5, 0.255)
	box.Size = UDim2.fromScale(PICTURE_WIDTH, 0.33)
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

	local sheet = LessonArt.sheet(UserInputService.TouchEnabled)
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
		LessonArt.paint(sheet, PICTURE, Skin.id(), t, Motion.reduced())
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

function InfiniteOfferUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud
	local p = Hud.panel(hud, "InfiniteOffer")
	p.Size = UDim2.fromScale(WIDTH, HEIGHT)
	panel = p
	local over = centred(p, "Done", "", UDim2.fromScale(0.8, 0.055), 0.045, Theme.star)
	over.FontFace = Look.BODY
	kicker = over
	centred(p, "Title", "TRY INFINITE", UDim2.fromScale(0.9, 0.115), 0.115).FontFace = Look.TITLE
	buildPicture(p)

	local goal = `Reach {InfiniteOffer.TARGET} points and win {InfiniteOffer.SHARDS} shards`
	centred(p, "Goal", goal, UDim2.fromScale(0.9, 0.072), 0.625, Theme.shard)

	local outline = Skin.colors().outline
	local play, playEdge =
		Look.newButton(p, "Play", "PLAY NOW", UDim2.fromScale(0.56, 0.14), UDim2.fromScale(0.22, 0.735), outline, true)
	GlassFx.breakable(play)
	local later, laterEdge =
		Look.newButton(p, "Later", "LATER", UDim2.fromScale(0.24, 0.075), UDim2.fromScale(0.38, 0.9), Look.SUB, false)
	laterEdge.Color = Look.SUB
	laterEdge.Transparency = 0.5
	Skin.bind(function(colors)
		Look.paint(play, colors.outline, true)
		playEdge.Color = colors.bright
	end)

	-- The buttons can still be hit while the card slides away.
	local function ready(): boolean
		return InfiniteOfferUi.isOpen() and os.clock() - openedAt >= SETTLE
	end
	play.Activated:Connect(function(input: InputObject)
		if ready() then
			GlassFx.shatter(play, input)
			InfiniteOfferUi.close()
			cb.play()
		end
	end)
	later.Activated:Connect(function()
		if ready() then
			InfiniteOfferUi.close()
			cb.later()
		end
	end)
	local shine = Motion.sheenLoop(play, 2.6)
	p:GetAttributeChangedSignal("Open"):Connect(function()
		if Hud.isPanelOpen(p) and not Motion.reduced() then
			shine:Play()
		else
			shine:Cancel()
		end
	end)
end

return InfiniteOfferUi
