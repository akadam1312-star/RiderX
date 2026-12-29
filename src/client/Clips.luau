--!strict
-- Clips to share. After a great run a small SHARE CLIP button comes up at the side of the
-- end screen. Only when it is pressed, RunController rides the end of the run again
-- (shared/RunTape) while Roblox films it, and then Roblox's own share window opens.
--
-- Roblox can't film what has already happened, films for 30 seconds at most, and leaves
-- every GUI and voice chat out of the picture. It mutes voice chat while filming, which is
-- one more reason never to film without being asked.

local CaptureService = game:GetService("CaptureService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")

local Hud = require("./Hud")
local Look = require("./Look")
local Motion = require("./Motion")
local Skin = require("./Skin")
local Theme = require("./Theme")

export type Callbacks = {
	-- Pressed: get the ride ready where the clip begins, and hold it there until isFilming.
	start: () -> (),
	-- No more to do, as `title` and a line about it: the clip is made, or it didn't work.
	over: (title: string, about: string) -> (),
}

local Clips = {}

local OFFER_AFTER = 2 -- seconds, once the end screen has said its piece
local SETTLE = 0.3 -- seconds before the button works, so a tap meant to ride on can't hit it
local START_WAIT = 6 -- seconds for Roblox to begin filming
local SAVE_WAIT = 12 -- and to hand over the clip
local MAX_FAILS = 2 -- then it isn't offered any more until you rejoin

type Stage = "idle" | "offered" | "starting" | "filming" | "saving"

local stage: Stage = "idle"
local token = 0 -- goes up whenever anything on its way no longer counts
local offeredAt = 0
local fails = 0
local maySend = false -- this player may share with others; if not, they can still save
local callbacks: Callbacks? = nil
local button: TextButton? = nil
local strip: TextLabel? = nil

local function showStrip(text: string?)
	local s = strip
	if s then
		s.Visible = text ~= nil
		s.Text = text or ""
	end
end

local function stopFilming()
	pcall(function()
		CaptureService:StopVideoCapture()
	end)
end

-- Take the button away and drop a clip that was being made.
function Clips.clear()
	token += 1
	if stage == "filming" then
		stopFilming()
	end
	stage = "idle"
	if button then
		button.Visible = false -- at once, or it would take presses meant for the next run
	end
	showStrip(nil)
end

-- Roblox is filming: play the ride.
function Clips.isFilming(): boolean
	return stage == "filming"
end

local function finish(title: string, about: string)
	Clips.clear()
	local cb = callbacks
	if cb then
		cb.over(title, about)
	end
end

local function fail(about: string)
	fails += 1
	finish("NO CLIP THIS TIME", about)
end

local function save(video: VideoCapture)
	pcall(function()
		CaptureService:PromptSaveCapturesToGallery({ video }, function() end)
	end)
end

-- Roblox's share window, or its save window for players who may not share.
local function share(video: VideoCapture)
	local shared = maySend
		and pcall(function()
			CaptureService:PromptShareCapture(Content.fromObject(video), "", function() end, function() end)
		end)
	if not shared then
		save(video)
	end
end

local function onReady(mine: number, result: Enum.VideoCaptureResult, video: VideoCapture?)
	if mine ~= token then
		return -- called off
	end
	local R = Enum.VideoCaptureResult
	if video and (result == R.Success or result == R.TimeLimitReached) then
		fails = 0
		stage = "idle" -- Roblox has stopped already
		finish("CLIP READY", "")
		share(video)
	elseif result == R.ScreenSizeChanged then
		fail("The screen changed size")
	else
		fail("Roblox couldn't film it")
	end
end

local function learnPolicy()
	local ok, allowed = pcall(function(): boolean
		local info = PolicyService:GetPolicyInfoForPlayerAsync(Players.LocalPlayer) :: any
		return info.IsContentSharingAllowed == true
	end)
	maySend = ok and allowed
end

-- Yields.
local function film()
	stage = "starting"
	showStrip("GETTING READY")
	local mine = token
	task.delay(START_WAIT, function()
		if mine == token and stage == "starting" then
			fail("Roblox didn't start filming")
		end
	end)
	learnPolicy()
	if mine ~= token then
		return
	end
	local ok, started = pcall(function(): Enum.VideoCaptureStartedResult
		return CaptureService:StartVideoCaptureAsync(function(...: any)
			onReady(mine, ...)
		end, nil :: any)
	end)
	local S = Enum.VideoCaptureStartedResult
	local filming = ok and started == S.Success
	if mine ~= token then
		if filming then
			stopFilming() -- called off while it was starting
		end
	elseif filming then
		stage = "filming"
		showStrip(`<font color="#{Theme.hazardMoving:ToHex()}">●</font>  FILMING YOUR RUN  ·  PRESS TO STOP`)
	elseif ok and started == S.NoDeviceSupport then
		fails = MAX_FAILS -- it never will
		fail("This device can't film clips")
	elseif ok and started == S.NoSpaceOnDevice then
		fail("There's no space left on this device")
	elseif ok and started == S.CapturingAlready then
		fail("Roblox is filming already")
	else
		fail("Roblox couldn't start filming")
	end
end

-- The ride is over: have Roblox make the clip.
function Clips.wrap()
	if stage ~= "filming" then
		return
	end
	stage = "saving"
	showStrip("MAKING YOUR CLIP")
	stopFilming()
	local mine = token
	task.delay(SAVE_WAIT, function()
		if mine == token then
			fail("Roblox didn't hand over the clip")
		end
	end)
end

-- Show the button, once the end screen has settled. `now`: right away (debug menu).
function Clips.offer(now: boolean?)
	local b = button
	if not b or stage ~= "idle" or (fails >= MAX_FAILS and not now) then
		return
	end
	stage = "offered"
	local mine = token
	task.delay(if now then 0 else OFFER_AFTER, function()
		if mine ~= token then
			return
		end
		offeredAt = os.clock()
		b.Visible = true
		Motion.slideIn(b, UDim2.fromScale(0.2, 0))
	end)
end

function Clips.build(hud: Hud.Hud, cb: Callbacks)
	callbacks = cb
	-- On the right under the LEVELS button, with room for one more in between: clear of the
	-- numbers in the middle, and of both thumbs.
	local size, place = UDim2.new(0.09, 40, 0.03, 26), UDim2.new(0.89, -40, 0.31, 32)
	local b, edge = Look.newButton(hud.gui, "ShareClip", "SHARE CLIP", size, place, Skin.colors().outline, false)
	b.ZIndex = 4 -- over the end screens, under the panels
	b.Visible = false
	button = b
	Skin.bind(function(colors)
		Look.paint(b, colors.outline, false)
		edge.Color = colors.outline
	end)
	b.Activated:Connect(function()
		if stage ~= "offered" or os.clock() - offeredAt < SETTLE then
			return
		end
		cb.start() -- clears the end screens, and with them the button
		film()
	end)

	local s = Look.quiet(hud.gui, "ClipStrip", "", UDim2.fromScale(0.5, 0.036), UDim2.fromScale(0.25, 0.115), Theme.text)
	s.TextXAlignment = Enum.TextXAlignment.Center
	s.RichText = true
	s.ZIndex = 4
	s.Visible = false
	strip = s
end

return Clips
