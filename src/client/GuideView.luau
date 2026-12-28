--!strict
-- What's on screen while a rider shows a stuck player the way (shared/Guide): a title, how
-- to skip it, and over the rider what to press now and next (shared/GuideArt draws it). The
-- ride itself is drawn by RunController with the ghost.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local BarArt = require(ReplicatedStorage.Shared.BarArt)
local Guide = require(ReplicatedStorage.Shared.Guide)
local GuideArt = require(ReplicatedStorage.Shared.GuideArt)
local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local PhaseBar = require("./PhaseBar")
local Skin = require("./Skin")
local Theme = require("./Theme")

local GuideView = {}

local ABOVE = 5.4 -- studs over the rider
local SMALLEST = 0.68 -- scale on small screens, so it stays readable on phones
local WORD_WIDE, WORD_TALL = 170, 46
local WHITE = Color3.new(1, 1, 1)

type Parts = { hud: Hud.Hud, holder: Frame, title: TextLabel, sign: Frame, word: TextLabel, art: Frame }

local parts: Parts? = nil
local state = GuideArt.new()
local canvas = BarArt.canvas()
local cells: { PhaseBar.Cell } = {}
local look: GuideArt.Look = { color = {}, bright = {}, phase = {} }

local function rgb(c: Color3): { number }
	return { c.R * 255, c.G * 255, c.B * 255 }
end

local function write(p: Parts, press: Guide.Press)
	p.word.Text = if press == "hold"
		then "HOLD"
		elseif press == "letgo" then "LET GO"
		elseif p.hud.isTouch then "TAP PHASE"
		else "SPACE"
	p.word.TextColor3 = if press == "phase" then Theme.giver:Lerp(WHITE, 0.4) else WHITE
	p.word.TextTransparency = if press == "letgo" then 0.3 else 0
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
	local touch = if UserInputService.TouchEnabled then "Tap" else "Click"
	local skip = Look.quiet(holder, "Skip", `{touch} to skip`, UDim2.fromScale(0.3, 0.036), UDim2.fromScale(0.35, 0.255), Look.SUB)
	skip.TextXAlignment = Enum.TextXAlignment.Center

	-- A point over the rider that the word and the drawing hang on.
	local sign = Instance.new("Frame")
	sign.Name = "Press"
	sign.Size = UDim2.new()
	sign.BackgroundTransparency = 1
	sign.Parent = holder
	local art = Instance.new("Frame")
	art.Name = "Art"
	art.Size = UDim2.new()
	art.BackgroundTransparency = 1
	art.Parent = sign
	local word = Look.text(sign, "Word", "", UDim2.new(), UDim2.new())
	word.FontFace = Look.LOUD
	word.TextXAlignment = Enum.TextXAlignment.Right
	word.AnchorPoint = Vector2.new(1, 0.5)
	return { hud = hud, holder = holder, title = title, sign = sign, word = word, art = art }
end

function GuideView.open(hud: Hud.Hud)
	local p = parts or build(hud)
	parts = p
	state = GuideArt.new()
	local colors = Skin.colors()
	look = { color = rgb(Look.bright(colors.outline)), bright = rgb(colors.outline:Lerp(WHITE, 0.8)), phase = rgb(Theme.giver) }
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
function GuideView.update(c: Guide.Clip, x: number, y: number, dt: number)
	local p = parts
	if not p then
		return
	end
	local press = Guide.press(c)
	local fresh = press ~= state.press
	GuideArt.step(state, press, dt)
	local size = p.hud.gui.AbsoluteSize
	local u = math.max(size.Y / 720, SMALLEST)
	if fresh then
		write(p, press)
		Motion.pop(p.word, 1.2)
	end
	p.word.Size = UDim2.fromOffset(WORD_WIDE * u, WORD_TALL * u)
	p.word.Position = UDim2.fromOffset(-(GuideArt.LIGHT + 14) * u, 0)
	local screen = workspace.CurrentCamera:WorldToViewportPoint(Vector3.new(x, y + ABOVE, 0))
	-- Never up into the title.
	p.sign.Position = UDim2.fromOffset(screen.X, math.clamp(screen.Y, size.Y * 0.36, size.Y * 0.88))
	GuideArt.paint(canvas, state, c.presses, Guide.tick(c), u, look, Motion.reduced())
	PhaseBar.show(p.art, canvas, cells)
end

return GuideView
