--!strict
-- The tutorial's hand on the screen for phones: it taps the real PHASE button when it's
-- time to, and presses the screen where a thumb would hold. shared/TapGuide says when.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BarArt = require(ReplicatedStorage.Shared.BarArt)
local Hud = require("./Hud")
local Motion = require("./Motion")
local PhaseBar = require("./PhaseBar")
local Skin = require("./Skin")
local TapArt = require(ReplicatedStorage.Shared.TapArt)
local TapGuide = require(ReplicatedStorage.Shared.TapGuide)
local WorldSkins = require(ReplicatedStorage.Shared.WorldSkins)

local TapView = {}

local HOLD_AT = Vector2.new(0.74, 0.58) -- clear of the bike, the board and the button
local SIZE = 0.21 -- of the screen's height
local FADE = 0.12 -- seconds

local canvas = BarArt.canvas()
local cells: { PhaseBar.Cell } = {}
local holder: Frame? = nil
local down = 0 -- eased, so the hand never jumps between pressing and not
local alpha = 0
local spot: string? = nil

function TapView.update(hud: Hud.Hud, show: TapGuide.Show?, dt: number)
	local button = hud.phaseButton
	if not button.Visible then
		show = nil -- a keyboard and mouse, the menu, an end screen or recording mode
	end
	alpha = math.clamp(alpha + (if show then dt else -dt) / FADE, 0, 1)
	local frame = holder
	if show == nil and (alpha <= 0 or not button.Visible) then
		alpha = 0
		if frame then
			frame.Visible = false
		end
		return
	end
	local hand: Frame
	if frame then
		hand = frame
	else
		local f = Instance.new("Frame")
		f.Name = "TapHand"
		f.BackgroundTransparency = 1
		f.Size = UDim2.fromOffset(0, 0)
		f.ZIndex = 3 -- over the button, under the panels
		f.Parent = hud.gui
		holder, hand = f, f
	end
	if show then
		if show.spot ~= spot then
			spot = show.spot
			down = 0
			alpha = 0
		end
		down += (show.down - down) * (1 - math.exp(-30 * dt))
	end

	local screen = hud.gui.AbsoluteSize
	local size = screen.Y * SIZE
	local at = screen * HOLD_AT
	local color = WorldSkins.get(Skin.id()).palette.giver
	local calm = Motion.reduced()
	canvas.count = 0
	if spot == "phase" then
		local r = button.AbsoluteSize.Y / 2
		local middle = button.AbsolutePosition - hud.gui.AbsolutePosition + button.AbsoluteSize / 2
		if show and not show.ready and not calm then
			for i = 0, 1 do
				TapArt.ripple(canvas, 0, 0, r, r * 1.7, (show.t / TapGuide.TAP + i * 0.5) % 1, size * 0.03, color)
			end
			local scale = Motion.scaleOf(button)
			scale.Scale *= 1 - 0.1 * down
		end
		-- Fingertip under the word, so it can still be read.
		TapArt.hand(canvas, 0, r * 0.42, size, if calm then 1 else down, alpha)
		at = middle
	else
		if show and down > 0.5 and not calm then
			for i = 0, 1 do
				TapArt.ripple(canvas, 0, 0, size * 0.1, size * 0.55, (show.t * 1.3 + i * 0.5) % 1, size * 0.035, color)
			end
		end
		TapArt.hand(canvas, 0, 0, size, down, alpha)
	end
	hand.Position = UDim2.fromOffset(at.X, at.Y)
	hand.Visible = true
	PhaseBar.show(hand, canvas, cells)
end

return TapView
