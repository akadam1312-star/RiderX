--!strict
-- The card after an early crash in infinite mode that points a new player at their next
-- level (shared/LevelNudge says who and how often). RunController opens it in place of
-- riding again. The big button rides that level, TRY AGAIN starts another infinite run.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardPicture = require("./CardPicture")
local GlassFx = require("./GlassFx")
local Hud = require("./Hud")
local LevelNudge = require(ReplicatedStorage.Shared.LevelNudge)
local LevelRegistry = require(ReplicatedStorage.Shared.LevelRegistry)
local Look = require("./Look")
local Motion = require("./Motion")
local Skin = require("./Skin")
local Theme = require("./Theme")

local LevelNudgeUi = {}

export type Callbacks = {
	play: (string) -> (), -- ride this level
	again: () -> (), -- another infinite run
}

local PICTURE = "flip"
local WIDTH, HEIGHT = 0.52, 0.76 -- of the screen
local SETTLE = 0.4 -- seconds before the buttons work, so a tap meant to ride again can't hit one

type Parts = {
	hud: Hud.Hud,
	panel: Frame,
	title: TextLabel,
	play: TextButton,
}

local parts: Parts? = nil
local target = "" -- the level on the card
local openedAt = 0

local function centred(parent: Instance, name: string, value: string, size: UDim2, y: number, color: Color3?): TextLabel
	local l = Look.text(parent, name, value, size, UDim2.fromScale((1 - size.X.Scale) / 2, y), color)
	l.TextXAlignment = Enum.TextXAlignment.Center
	return l
end

function LevelNudgeUi.isOpen(): boolean
	local p = parts
	return p ~= nil and Hud.isPanelOpen(p.panel)
end

function LevelNudgeUi.close()
	local p = parts
	if p and LevelNudgeUi.isOpen() then
		Hud.closePanels(p.hud)
	end
end

function LevelNudgeUi.open(levelId: string)
	local p, level = parts, LevelRegistry.get(levelId)
	if not p or not level then
		return
	end
	target = levelId
	local name = level.def.name
	p.title.Text = string.upper(name)
	p.play.Text = `PLAY {LevelNudge.shortName(name)}`
	openedAt = os.clock()
	Hud.openPanel(p.hud, p.panel)
end

function LevelNudgeUi.build(hud: Hud.Hud, cb: Callbacks)
	local panel = Hud.panel(hud, "LevelNudge")
	panel.Size = UDim2.fromScale(WIDTH, HEIGHT)
	centred(panel, "Kicker", "INFINITE GETS HARD FAST", UDim2.fromScale(0.8, 0.055), 0.045, Theme.star).FontFace = Look.BODY
	local title = centred(panel, "Title", "", UDim2.fromScale(0.9, 0.115), 0.115)
	title.FontFace = Look.TITLE

	CardPicture.build(panel, PICTURE)
	centred(panel, "Why", "Learn the moves here, then beat your score", UDim2.fromScale(0.9, 0.065), 0.63, Look.SUB).FontFace = Look.BODY

	local play, playEdge = Look.newButton(
		panel,
		"Play",
		"",
		UDim2.fromScale(0.56, 0.14),
		UDim2.fromScale(0.22, 0.735),
		Skin.colors().outline,
		true
	)
	GlassFx.breakable(play)
	local again, againEdge =
		Look.newButton(panel, "Again", "TRY AGAIN", UDim2.fromScale(0.3, 0.075), UDim2.fromScale(0.35, 0.9), Look.SUB, false)
	againEdge.Color = Look.SUB
	againEdge.Transparency = 0.5
	parts = { hud = hud, panel = panel, title = title, play = play }
	Skin.bind(function(colors)
		Look.paint(play, colors.outline, true)
		playEdge.Color = colors.bright
	end)

	-- The buttons can still be hit while the card slides away.
	local function ready(): boolean
		return LevelNudgeUi.isOpen() and os.clock() - openedAt >= SETTLE
	end
	play.Activated:Connect(function(input: InputObject)
		if ready() then
			GlassFx.shatter(play, input)
			LevelNudgeUi.close()
			cb.play(target)
		end
	end)
	local function skip()
		if ready() then
			LevelNudgeUi.close()
			cb.again()
		end
	end
	again.Activated:Connect(skip)
	Hud.setBack(panel, skip)
	local shine = Motion.sheenLoop(play, 2.6)
	panel:GetAttributeChangedSignal("Open"):Connect(function()
		if Hud.isPanelOpen(panel) and not Motion.reduced() then
			shine:Play()
		else
			shine:Cancel()
		end
	end)
end

return LevelNudgeUi
