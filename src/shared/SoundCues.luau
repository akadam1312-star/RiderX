--!strict
-- Which sound effects a simulation event plays. Pure, so it is unit-tested headlessly.

local SfxConfig = require("./SfxConfig")
local Types = require("./Types")

local SoundCues = {}

export type Cue = {
	name: string,
	speed: number, -- playback speed (pitch); 1 = as recorded
	volume: number, -- multiplier
}

local function cue(name: string, speed: number?, volume: number?): Cue
	return { name = name, speed = speed or 1, volume = volume or 1 }
end

local function semitones(n: number): number
	return 2 ^ (n / 12)
end

-- Playback speed of the i-th note of the flip scale; past the top it stays on the last one.
function SoundCues.noteSpeed(i: number): number
	local steps = SfxConfig.flipSteps
	return semitones(steps[math.clamp(i, 1, #steps)])
end

function SoundCues.forEvent(e: Types.SimEvent): { Cue }
	if e.kind == "Flip" then
		return { cue("flip", SoundCues.noteSpeed(e.count)) }
	elseif e.kind == "Land" then
		if e.flips <= 0 then
			return {}
		end
		local out: { Cue }
		if e.flips >= 4 then
			local extra = e.flips - 4
			out = {
				cue(
					"land4",
					1 + math.min(extra, 4) * SfxConfig.bigFlipPitch,
					1 + math.min(extra, 4) * SfxConfig.bigFlipVolume
				),
			}
		else
			out = { cue(`land{e.flips}`) }
		end
		if e.perfect then
			table.insert(out, cue("perfect"))
		end
		return out
	elseif e.kind == "Crash" then
		return { cue("crash") }
	elseif e.kind == "PhaseStart" then
		return { cue("phaseStart") }
	elseif e.kind == "PhaseEnd" then
		return { cue("phaseEnd", 1, 0.8) }
	elseif e.kind == "ShardPickup" then
		return { cue("chime") }
	elseif e.kind == "Gadget" then
		if e.what == "fire" or e.what == "boost" then
			return { cue("phaseStart", 1.15, 0.7) }
		elseif e.what == "bounce" then
			return { cue("flip", 0.7) }
		elseif e.what == "portal" then
			return { cue("phaseEnd", 1.3, 0.9) }
		elseif e.what == "enter" then
			return { cue("chime", semitones(-12), 0.5) }
		end
		return { cue("perfect", 0.8) } -- a saw sets off
	elseif e.kind == "PhaseRefill" then
		return { cue("chime", semitones(-5), 0.8) }
	end
	return {}
end

-- Start and length (seconds) of an effect in the sprite file, or nil if unknown.
function SoundCues.region(name: string): (number?, number?)
	for i, fx in SfxConfig.effects do
		if fx.name == name then
			return (i - 1) * SfxConfig.slot, fx.length
		end
	end
	return nil, nil
end

-- Where a win animation's sound is: which of SfxConfig.win.files, and its start and length
-- (seconds) in there. Nil if it has none.
function SoundCues.winRegion(kind: string): (number?, number?, number?)
	for n, file in SfxConfig.win.files do
		for i, fx in file.effects do
			if fx.name == kind then
				return n, (i - 1) * SfxConfig.win.slot, fx.length
			end
		end
	end
	return nil, nil, nil
end

return SoundCues
