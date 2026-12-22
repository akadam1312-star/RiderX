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

function Sfx.start()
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
