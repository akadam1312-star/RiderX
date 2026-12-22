--!strict
-- Pure mix rules for the music: from what the bike is doing to a target volume and
-- equaliser setting. No Roblox instances here, so it is unit-tested headlessly.

local MusicConfig = require("./MusicConfig")

local MusicMix = {}

export type Mix = {
	volume: number, -- 0..1 multiplier on top of the master volume
	highGain: number, -- dB, for an EqualizerSoundEffect
	midGain: number,
}

export type RideInfo = {
	riding: boolean,
	phasing: boolean,
	chain: number, -- flips in the current chain, including the jump in progress
}

function MusicMix.target(info: RideInfo): Mix
	if not info.riding then
		return {
			volume = MusicConfig.idleVolume,
			highGain = MusicConfig.idleMuffle,
			midGain = MusicConfig.idleMidCut,
		}
	end
	local volume = 1 - MusicConfig.chainMax - MusicConfig.phaseVolume
	volume += math.min(math.max(info.chain, 0) * MusicConfig.chainStep, MusicConfig.chainMax)
	local high = 0
	if info.phasing then
		volume += MusicConfig.phaseVolume
		high = MusicConfig.phaseBright
	end
	return { volume = math.clamp(volume, 0, 1), highGain = high, midGain = 0 }
end

-- Moves `current` toward `target` by an exponential step; `rate` is per second.
function MusicMix.approach(current: Mix, target: Mix, rate: number, dt: number): Mix
	local a = 1 - math.exp(-rate * dt)
	return {
		volume = current.volume + (target.volume - current.volume) * a,
		highGain = current.highGain + (target.highGain - current.highGain) * a,
		midGain = current.midGain + (target.midGain - current.midGain) * a,
	}
end

-- The track list for a mode: its own, else the level tracks.
function MusicMix.playlist(mode: MusicConfig.Mode): { number }
	local own = MusicConfig.tracks[mode]
	if own and #own > 0 then
		return own
	end
	return MusicConfig.tracks.levels or {}
end

-- A level's number, from the digits in its id ("level07" = 7, "level18" = 18), so
-- levels can be added out of order or with gaps. The tutorial is 0. An id without a
-- number falls back to `index`, its place in play order after the tutorial.
function MusicMix.levelNumber(id: string, index: number?): number?
	if id == "tutorial" then
		return 0
	end
	local digits = string.match(id, "(%d+)$")
	if digits then
		return tonumber(digits)
	end
	return index
end

-- Which soundtrack a level plays, from its number (1 = first level after the tutorial).
-- The tutorial (0) has its own; anything unnumbered plays the main `levels` list.
function MusicMix.levelMode(levelNumber: number?): MusicConfig.Mode
	if levelNumber == nil or levelNumber < 0 then
		return "levels"
	elseif levelNumber == 0 then
		return "tutorial"
	elseif levelNumber <= 10 then
		return "levels1"
	elseif levelNumber <= 15 then
		return "levels2"
	elseif levelNumber <= 20 then
		return "levels2b"
	end
	return "levels3"
end

-- Order to play `count` tracks in, shuffled with `nextInt(lo, hi)` (Random:NextInteger),
-- never starting with `avoid` (the index that just played) when there is a choice.
function MusicMix.shuffle(count: number, nextInt: (number, number) -> number, avoid: number?): { number }
	local order = table.create(count, 0)
	for i = 1, count do
		order[i] = i
	end
	for i = count, 2, -1 do
		local j = nextInt(1, i)
		order[i], order[j] = order[j], order[i]
	end
	if avoid and count > 1 and order[1] == avoid then
		order[1], order[count] = order[count], order[1]
	end
	return order
end

-- Whether the local rider is in first place, with hysteresis: you take the lead only once
-- you are `margin` ahead of everyone, and lose it only once someone is `margin` ahead of you.
-- `others` are the other riders' x positions; alone in a race you are always leading.
function MusicMix.isLeading(myX: number, others: { number }, wasLeading: boolean, margin: number): boolean
	local best = -math.huge
	for _, x in others do
		best = math.max(best, x)
	end
	if wasLeading then
		return best <= myX + margin
	end
	return myX > best + margin
end

return MusicMix
