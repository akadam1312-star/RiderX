--!strict
-- Background music. Plays a shuffled playlist per mode (levels, infinite, race),
-- crossfades between tracks and modes, and shapes the mix from the ride: muffled while
-- not riding, a little louder with each flip in a chain, brighter while phasing.
-- Tracks live in shared/MusicConfig; the mix rules in shared/MusicMix.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local Hud = require("./Hud")
local MusicConfig = require(ReplicatedStorage.Shared.MusicConfig)
local MusicMix = require(ReplicatedStorage.Shared.MusicMix)
local Types = require(ReplicatedStorage.Shared.Types)

local Music = {}

local LOAD_TIMEOUT = 8 -- seconds; a track that hasn't loaded by then is skipped

type Voice = {
	sound: Sound,
	gain: number, -- crossfade gain, 0..1
	fadingOut: boolean,
	startedAt: number,
}

local group: SoundGroup? = nil
local eq: EqualizerSoundEffect? = nil
local button: TextButton? = nil
local muted = false
local rng = Random.new()

local mode: MusicConfig.Mode? = nil
local playlist: { number } = {}
local order: { number } = {}
local orderPos = 0
local lastIndex: number? = nil
local voices: { Voice } = {}
local current: Voice? = nil
local failed: { [number]: boolean } = {} -- track ids that never loaded, skipped from then on
local mix: MusicMix.Mix = { volume = MusicConfig.idleVolume, highGain = 0, midGain = 0 }

local function anyTracks(): boolean
	for _, list in MusicConfig.tracks do
		if #list > 0 then
			return true
		end
	end
	return false
end

local function fadeOutCurrent()
	local v = current
	if v then
		v.fadingOut = true
	end
	current = nil
end

local function playNext()
	fadeOutCurrent()
	local count = #playlist
	if count == 0 then
		return
	end
	-- Find the next track that hasn't failed to load; give up after one full pass.
	for _ = 1, count do
		if orderPos >= #order then
			order = MusicMix.shuffle(count, function(lo: number, hi: number): number
				return rng:NextInteger(lo, hi)
			end, lastIndex)
			orderPos = 0
		end
		orderPos += 1
		local index = order[orderPos]
		local id = playlist[index]
		if not failed[id] then
			lastIndex = index
			local sound = Instance.new("Sound")
			sound.Name = `Music{id}`
			sound.SoundId = `rbxassetid://{id}`
			sound.Looped = count == 1
			sound.Volume = 0
			sound.SoundGroup = group
			sound.Parent = SoundService
			sound:Play()
			local v: Voice = { sound = sound, gain = 0, fadingOut = false, startedAt = os.clock() }
			table.insert(voices, v)
			current = v
			return
		end
	end
end

local function setMode(newMode: MusicConfig.Mode)
	mode = newMode
	local list = MusicMix.playlist(newMode)
	if list == playlist then
		return -- same tracks (a mode falling back to the level list): keep playing
	end
	playlist = list
	order = {}
	orderPos = 0
	lastIndex = nil
	playNext()
end

local function refreshButton()
	local b = button
	if b then
		b.Text = if muted then "MUSIC OFF" else "MUSIC ON"
	end
end

function Music.isMuted(): boolean
	return muted
end

function Music.setMuted(value: boolean)
	muted = value
	refreshButton()
end

function Music.start(hud: Hud.Hud)
	local g = Instance.new("SoundGroup")
	g.Name = "Music"
	g.Volume = 0
	g.Parent = SoundService
	local e = Instance.new("EqualizerSoundEffect")
	e.LowGain = 0
	e.MidGain = 0
	e.HighGain = 0
	e.Parent = g
	group = g
	eq = e
	if anyTracks() then
		local b = Hud.topButton(hud, "MusicButton", "MUSIC ON", 4)
		b.Activated:Connect(function()
			Music.setMuted(not muted)
		end)
		button = b
		refreshButton()
	end
end

-- Called every frame with the mode and the local bike state (nil before the first run).
function Music.update(dt: number, newMode: MusicConfig.Mode, s: Types.BikeState?)
	local g = group
	if g == nil then
		return
	end
	if newMode ~= mode then
		setMode(newMode)
	end

	local info: MusicMix.RideInfo = {
		riding = s ~= nil and s.status == "running" and s.tick > 0,
		phasing = s ~= nil and s.phaseTime > 0,
		chain = if s then BikeSim.displayChain(s) else 0,
	}
	mix = MusicMix.approach(mix, MusicMix.target(info), MusicConfig.smoothing, dt)
	g.Volume = if muted then 0 else MusicConfig.volume * mix.volume
	local e = eq
	if e then
		e.HighGain = mix.highGain
		e.MidGain = mix.midGain
	end

	-- Next track: crossfade in before this one ends, or skip one that won't load.
	local cur = current
	if cur then
		local sound = cur.sound
		local now = os.clock()
		if not sound.IsLoaded then
			if now - cur.startedAt > LOAD_TIMEOUT then
				local id = playlist[lastIndex or 0]
				if id then
					failed[id] = true
					warn(`[Music] track {id} did not load; skipping it (check the id in MusicConfig)`)
				end
				playNext()
			end
		elseif not sound.Looped and sound.TimeLength > 0 then
			local left = sound.TimeLength - sound.TimePosition
			if left <= MusicConfig.crossfade or (not sound.IsPlaying and now - cur.startedAt > 1) then
				playNext()
			end
		end
	end

	local step = dt / math.max(MusicConfig.crossfade, 0.01)
	for i = #voices, 1, -1 do
		local v = voices[i]
		if v.fadingOut then
			v.gain -= step
			if v.gain <= 0 then
				v.sound:Destroy()
				table.remove(voices, i)
				continue
			end
		else
			v.gain = math.min(v.gain + step, 1)
		end
		v.sound.Volume = v.gain
	end
end

return Music
