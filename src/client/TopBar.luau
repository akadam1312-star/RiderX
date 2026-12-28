--!strict
-- How high Roblox's own bar along the top of the screen is (its menu and chat buttons).
-- GuiService:GetGuiInset() says 0 for the first moments after joining and there is no event
-- for when it changes, so never read it once while building: use TopBar.bind.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

export type Listener = (bar: number, screen: number) -> ()

local TopBar = {}

local listeners: { Listener } = {}
local screenGui: ScreenGui? = nil
local bar, screen = 0, 0

local function measure(): boolean
	local gui = screenGui
	local nextBar = GuiService:GetGuiInset().Y
	local nextScreen = if gui then gui.AbsoluteSize.Y else 0
	if nextBar == bar and nextScreen == screen then
		return false
	end
	bar, screen = nextBar, nextScreen
	return true
end

-- `gui` fills the whole screen, under the bar too.
function TopBar.start(gui: ScreenGui)
	screenGui = gui
	measure()
	RunService.Heartbeat:Connect(function()
		if measure() then
			for _, listener in listeners do
				listener(bar, screen)
			end
		end
	end)
end

-- Calls `listener` now, and again whenever the bar or the screen changes height (pixels).
function TopBar.bind(listener: Listener)
	table.insert(listeners, listener)
	listener(bar, screen)
end

function TopBar.get(): (number, number)
	return bar, screen
end

return TopBar
