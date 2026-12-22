--!strict
-- Background music. Plays a shuffled playlist per mode (menu, tutorial, level groups,
-- infinite, race), crossfades between tracks and modes, and shapes the mix from the ride: muffled while
-- not riding, a little louder with each flip in a chain, brighter while phasing.
-- In races (when MusicConfig.race has both ids) two synced versions of the race track
-- play at once: first place hears one, everyone behind hears the other, and an overtake
-- crossfades between them on the beat.
-- Tracks live in shared/MusicConfig; the mix rules in shared/MusicMix.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local Hud = require("./Hud")
local MusicConfig = require(ReplicatedStorage.Shared.MusicConfig)
local MusicMix = require(ReplicatedStorage.Shared.MusicMix)
local Remotes = require("./Remotes")
local Types = require(ReplicatedStorage.Shared.Types)

local Music = {}

local LOAD_TIMEOUT = 8 -- seconds; a track that hasn't loaded by then is skipped
local RESYNC = 0.08 -- seconds of drift between the two race layers before they are realigned

type Voice = {
	sound: Sound,
	id: number,
	gain: number, -- crossfade gain, 0..1
	target: number, -- where gain is heading
	fade: number, -- seconds for a full fade
	dispose: boolean, -- destroy once faded out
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

-- Race layers (leader / chaser), when in use.
local leaderVoice: Voice? = nil
local chaserVoice: Voice? = nil
local leading = false
local othersX: { number } = {}

local function anyTracks(): boolean
	for _, list in MusicConfig.tracks do
		if #list > 0 then
			return true
		end
	end
	return MusicConfig.race.leader > 0 and MusicConfig.race.chaser > 0
end

local function raceLayers(): boolean
	return MusicConfig.race.leader > 0 and MusicConfig.race.chaser > 0
end

local function newVoice(id: number, looped: boolean, gain: number, target: number): Voice
	local sound = Instance.new("Sound")
	sound.Name = `Music{id}`
	sound.SoundId = `rbxassetid://{id}`
	sound.Looped = looped
	sound.Volume = 0
	sound.SoundGroup = group
	sound.Parent = SoundService
	local v: Voice = {
		sound = sound,
		id = id,
		gain = gain,
		target = target,
		fade = MusicConfig.crossfade,
		dispose = false,
		startedAt = os.clock(),
	}
	table.insert(voices, v)
	return v
end

local function fadeOut(v: Voice?)
	if v then
		v.target = 0
		v.fade = MusicConfig.crossfade
		v.dispose = true
	end
end

local function stopLayers()
	fadeOut(leaderVoice)
	fadeOut(chaserVoice)
	leaderVoice = nil
	chaserVoice = nil
end

local function playNext()
	fadeOut(current)
	current = nil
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
			local v = newVoice(id, count == 1, 0, 1)
			v.sound:Play()
			current = v
			return
		end
	end
end

local function startLayers()
	fadeOut(current)
	current = nil
	playlist = {}
	leading = false
	local lead = newVoice(MusicConfig.race.leader, true, 0, 0)
	local chase = newVoice(MusicConfig.race.chaser, true, 0, 1)
	-- Start both in the same frame so they stay on the same beat.
	lead.sound:Play()
	chase.sound:Play()
	leaderVoice = lead
	chaserVoice = chase
end

local function setMode(newMode: MusicConfig.Mode)
	local wasRace = mode == "race"
	mode = newMode
	if newMode == "race" and raceLayers() then
		startLayers()
		return
	end
	if wasRace then
		stopLayers()
	end
	local list = MusicMix.playlist(newMode)
	if list == playlist and current then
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

local function onRacePos(list: unknown)
	if typeof(list) ~= "table" then
		return
	end
	local me = Players.LocalPlayer.UserId
	local xs: { number } = {}
	for _, pos in list :: { Types.RiderPos } do
		if typeof(pos) == "table" and pos.id ~= me and typeof(pos.x) == "number" then
			table.insert(xs, pos.x)
		end
	end
	othersX = xs
end

function Music.isMuted(): boolean
	return muted
end

function Music.setMuted(value: boolean)
	muted = value
	refreshButton()
end

-- Settings saved with the profile (shared/Settings), applied when it first arrives.
function Music.applySaved(settings: { [string]: any })
	if typeof(settings.music) == "boolean" then
		Music.setMuted(not settings.music)
	end
end

-- How loud the music is this instant (0 to about 1000), for screens that move with it.
function Music.loudness(): number
	local v = if leading then leaderVoice else (chaserVoice or current)
	return if v and v.sound.IsLoaded and not muted then v.sound.PlaybackLoudness else 0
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
	Remotes.RacePos.OnClientEvent:Connect(onRacePos)
	if anyTracks() then
		local b = Hud.topButton(hud, "MusicButton", "MUSIC ON", 4)
		b.Activated:Connect(function()
			Music.setMuted(not muted)
			Remotes.Shop:FireServer("setting", "music", not muted) -- saved with the profile
		end)
		button = b
		refreshButton()
	end
end

local function updateLayers(s: Types.BikeState?)
	local lead, chase = leaderVoice, chaserVoice
	if lead == nil or chase == nil then
		return
	end
	if s then
		local now = MusicMix.isLeading(s.x, othersX, leading, MusicConfig.race.leadMargin)
		if now ~= leading then
			leading = now
			lead.fade = MusicConfig.race.overtakeFade
			chase.fade = MusicConfig.race.overtakeFade
		end
	end
	lead.target = if leading then 1 else 0
	chase.target = if leading then 0 else 1
	-- Keep the two layers on the same beat.
	local a, b = lead.sound, chase.sound
	if a.IsLoaded and b.IsLoaded and math.abs(a.TimePosition - b.TimePosition) > RESYNC then
		b.TimePosition = a.TimePosition
	end
end

local function updatePlaylist()
	-- Next track: crossfade in before this one ends, or skip one that won't load.
	local cur = current
	if cur == nil then
		return
	end
	local sound = cur.sound
	local now = os.clock()
	if not sound.IsLoaded then
		if now - cur.startedAt > LOAD_TIMEOUT then
			failed[cur.id] = true
			warn(`[Music] track {cur.id} did not load; skipping it (check the id in MusicConfig)`)
			playNext()
		end
	elseif not sound.Looped and sound.TimeLength > 0 then
		local left = sound.TimeLength - sound.TimePosition
		if left <= MusicConfig.crossfade or (not sound.IsPlaying and now - cur.startedAt > 1) then
			playNext()
		end
	end
end

-- Called every frame with the mode and the local bike state (nil before the first run).
function Music.update(dt: number, newMode: MusicConfig.Mode, s: Types.BikeState?)
	local g = group
	if g == nil then
		return
	end
	if newMode ~= mode then
		othersX = {}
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

	if leaderVoice then
		updateLayers(s)
	else
		updatePlaylist()
	end

	for i = #voices, 1, -1 do
		local v = voices[i]
		local step = dt / math.max(v.fade, 0.01)
		if v.gain < v.target then
			v.gain = math.min(v.gain + step, v.target)
		elseif v.gain > v.target then
			v.gain = math.max(v.gain - step, v.target)
		end
		if v.dispose and v.gain <= 0 then
			v.sound:Destroy()
			table.remove(voices, i)
			continue
		end
		v.sound.Volume = v.gain
	end
end

return Music
