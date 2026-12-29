--!strict
-- The TRY INFINITE card: shown once, after a level, to players who have never ridden
-- infinite mode (shared/InfiniteOffer says who and what for). RunController opens it in
-- place of going on to the next level. PLAY NOW starts an infinite run, LATER goes on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardPicture = require("./CardPicture")
local GlassFx = require("./GlassFx")
local Hud = require("./Hud")
local InfiniteOffer = require(ReplicatedStorage.Shared.InfiniteOffer)
local Look = require("./Look")
local Motion = require("./Motion")
local Skin = require("./Skin")
local Theme = require("./Theme")

local InfiniteOfferUi = {}

export type Callbacks = {
	play: () -> (),
	later: () -> (),
}

local PICTURE = "endless"
local WIDTH, HEIGHT = 0.52, 0.76 -- of the screen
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

function InfiniteOfferUi.build(hud: Hud.Hud, cb: Callbacks)
	hudRef = hud
	local p = Hud.panel(hud, "InfiniteOffer")
	p.Size = UDim2.fromScale(WIDTH, HEIGHT)
	panel = p
	local over = centred(p, "Done", "", UDim2.fromScale(0.8, 0.055), 0.045, Theme.star)
	over.FontFace = Look.BODY
	kicker = over
	centred(p, "Title", "TRY INFINITE", UDim2.fromScale(0.9, 0.115), 0.115).FontFace = Look.TITLE
	CardPicture.build(p, PICTURE)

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
	local function skip()
		if ready() then
			InfiniteOfferUi.close()
			cb.later()
		end
	end
	later.Activated:Connect(skip)
	Hud.setBack(p, skip)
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
