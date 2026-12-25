--!strict
-- Instrument sound effects for flips, landings, phase and crashes. Every effect is a window
-- of one uploaded audio file (see shared/SfxConfig); which effects an event plays is decided
-- in shared/SoundCues.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SfxConfig = require(ReplicatedStorage.Shared.SfxConfig)
local SoundCues = require(ReplicatedStorage.Shared.SoundCues)
local Types = require(ReplicatedStorage.Shared.Types)

local Sfx = {}

local template: Sound? = nil
local winSounds: { [number]: Sound } = {} -- the win animations' own files, by SfxConfig.win.files
local winSound: Sound? = nil -- the one in use
local winPlay = 0 -- counts plays and stops, so an old one never touches a new one
local winPlaying = false

local function loadWinSounds()
	local win = SfxConfig.win
	local group = Instance.new("SoundGroup")
	group.Name = "WinSfx"
	group.Volume = win.volume
	group.Parent = SoundService
	for n, file in win.files do
		if file.sprite > 0 then
			local s = Instance.new("Sound")
			s.Name = "WinSfx"
			s.SoundId = `rbxassetid://{file.sprite}`
			s.SoundGroup = group
			s.Parent = group -- starts loading now, long before the first win
			winSounds[n] = s
		end
	end
end

function Sfx.start()
	loadWinSounds()
	if SfxConfig.sprite <= 0 then
		return
	end
	local group = Instance.new("SoundGroup")
	group.Name = "Sfx"
	group.Volume = SfxConfig.volume
	group.Parent = SoundService
	local s = Instance.new("Sound")
	s.Name = "SfxTemplate"
	s.SoundId = `rbxassetid://{SfxConfig.sprite}`
	s.PlaybackRegionsEnabled = true
	s.SoundGroup = group
	s.Parent = group -- loads the file once; each play is a clone
	template = s
end

function Sfx.play(name: string, speed: number?, volume: number?)
	local t = template
	if t == nil then
		return
	end
	local start, length = SoundCues.region(name)
	if start == nil or length == nil then
		return
	end
	local s = t:Clone() :: Sound
	s.PlaybackRegion = NumberRange.new(start, start + length)
	s.PlaybackSpeed = speed or 1
	s.Volume = volume or 1
	s.Parent = t.Parent
	s:Play()
	task.delay(length / (speed or 1) + 0.5, function()
		s:Destroy()
	end)
end

-- The sound of a win animation that started at `started` (os.clock), if it has one. A file
-- that is still loading joins in at the right moment instead of playing late.
function Sfx.playWin(kind: string, started: number)
	Sfx.stopWin()
	local file, from, length = SoundCues.winRegion(kind)
	local s = if file then winSounds[file] else nil
	if s == nil or from == nil or length == nil then
		return
	end
	local last = winSound
	if last and last ~= s then
		last:Stop() -- in another file, so it wouldn't be taken over
	end
	winSound = s
	winPlay += 1
	local play = winPlay
	task.spawn(function()
		while not s.IsLoaded do
			task.wait()
			if play ~= winPlay or os.clock() - started >= length then
				return
			end
		end
		local into = os.clock() - started
		winPlaying = true
		s.Volume = 1
		s.TimePosition = from + into
		s:Play()
		task.wait(length - into)
		if play == winPlay then
			s:Stop()
			winPlaying = false
		end
	end)
end

-- Fade it out: you rode on before it was over.
function Sfx.stopWin()
	winPlay += 1
	local s = winSound
	if s == nil or not winPlaying then
		return
	end
	winPlaying = false
	local play = winPlay
	task.spawn(function()
		local fade = SfxConfig.win.fade
		local left = fade
		while left > 0 do
			left -= task.wait()
			if play ~= winPlay then
				return -- the next one has it now
			end
			s.Volume = math.max(0, left / fade)
		end
		s:Stop()
	end)
end

-- How much of the music should be heard right now: it steps back for a win animation.
function Sfx.musicShare(): number
	return if winPlaying then SfxConfig.win.musicShare else 1
end

-- A quiet pluck for the menus: note 1, 2, 3... climbs the same scale as flips do.
function Sfx.note(i: number, volume: number?)
	Sfx.play("flip", SoundCues.noteSpeed(i), volume or 0.35)
end

function Sfx.onEvent(e: Types.SimEvent)
	for _, c in SoundCues.forEvent(e) do
		Sfx.play(c.name, c.speed, c.volume)
	end
end

return Sfx
