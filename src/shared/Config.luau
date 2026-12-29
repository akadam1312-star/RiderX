--!strict
-- All tuning lives here so the game can be renamed and rebalanced in one place.
-- Shared by client (prediction) and server (authority): change both together.

local Config = {}

-- Working name, not trademark-cleared yet. Every player-facing mention reads from here.
Config.GAME_NAME = "PhaseFlipper"

-- Shown next to the title in the HUD, so it is easy to tell which build Studio is running.
Config.BUILD = "v1.87"

-- Roblox user ids allowed to open the debug menu (checked on the server). In Studio
-- the menu always works, for testing.
Config.DEBUG_USER_IDS = {} :: { number }

-- Roblox usernames, in lower case, that may do everything the game's owner may: the debug
-- menu, FILM, spectating, recording mode (server/Owner checks). A username belongs to one
-- account, and Roblox never gives a used one to somebody else, but after a name change the
-- new name has to go here. This is the account adam films with.
Config.CREW = { "adamsaltl" }

Config.TICK_RATE = 60
Config.DT = 1 / Config.TICK_RATE

Config.Bike = {
	halfWheelBase = 1.9, -- distance from body centre to each axle, studs
	wheelRadius = 1.0,
	bodyRadius = 0.9, -- collision circle at the body centre (rider/frame)
	bellyClearance = 0.3, -- the underside, between the wheels, stays this far off the ground
	headHeight = 1.4, -- roof point above body centre, in body space; touching ground = crash
}

Config.Physics = {
	gravity = 80, -- floaty: long airtime for flips
	accel = 55, -- ground acceleration while holding
	rollDrag = 0.25, -- per-second linear drag on the ground
	minSpeed = -30,
	maxSpeed = 90,
	phaseMaxSpeed = 125,
	overSpeedDecay = 40, -- how fast speed above the cap bleeds off, studs/s^2
	spinAccel = 60, -- rad/s^2 while holding in the air
	spinMax = 10, -- rad/s
	spinDamping = 7, -- per-second decay of spin when released
	liftoffEpsilon = 0.05,
	ledgeCatch = 2, -- a wheel this far below a ledge still gets up onto it; any lower hits its side
}

-- Riding the outside of a spinning disc. Holding keeps the wheels stuck to the rim, all
-- the way round if you like; let go and only gravity holds you, so on the side you fly
-- off along the rim (that's how you jump from disc to disc).
Config.Circle = {
	accel = 30, -- throttle on a disc (less bite than on the ground)
	maxSpeed = 45, -- speed relative to the rim
	landTolerance = math.rad(60), -- same as ground landings
}

-- Curved track (bowls, folds, overhangs). Same rule as discs: hold to stick to it, even
-- upside down or round the outside of a bend at full speed; let go and only speed and
-- gravity keep you on. Too slow and you drop off whatever you do.
Config.Curve = {
	accel = 85, -- throttle on a curve: just beats gravity, so holding never stalls on a wall
	gripSpeed = 8, -- slower than this, holding doesn't grip
	landTolerance = math.rad(60),
}

-- Anti-gravity zones (LevelDef.zones). Tuned so they're fun for a big floaty jump but
-- useless for farming flips.
Config.Zone = {
	maxFlips = 2, -- flips a zone counts per run unless the zone says otherwise
	minDrift = 32, -- in a zone you always drift forward at least this fast, studs/s
	driftAccel = 70, -- how hard the zone pushes you up to that drift
	maxRise = 38, -- a lifting zone can't throw you upward faster than this
}

-- Gadgets (LevelDef.gadgets, shared/Gadgets).
Config.Gadget = {
	cannonCatch = 5.5, -- this close to the pivot and you're in the barrel
	cannonHold = 10, -- ticks you have to hold before letting go fires it
	rearmTicks = 20, -- ticks in the air before another cannon can catch you
	ropeShortest = 9,
	ropeTicks = 6, -- ticks in the air before you can grab a rope
	ropeKeep = 0.85, -- share of your speed that always goes into the swing
	ropeMaxSpeed = 105,
	boostAccel = 700,
}

-- Crumbling track: a plank falls this long after a wheel first touches it, and grows
-- back this long after falling. Riding at normal speed you're always off it in time.
Config.Crumble = {
	delay = 0.35, -- seconds from first touch to falling
	down = 3.0, -- seconds it stays gone
}

-- Levels where a crash puts you back a little instead of ending the run (LevelDef.checkpoints)
-- and cues that wait for you to phase (LevelDef.cues). Only the tutorial has them.
Config.Checkpoint = {
	downTicks = 75, -- how long you lie there: time to read what went wrong
	helpAfter = 2, -- crashes at one place before a bad landing there is set right for you
	cuePhase = 0.7, -- seconds of phase you have at least when leaving a cue...
	cueSpeed = 60, -- ...and how fast you go at least
}

Config.Score = {
	flipPoints = 1, -- per flip: a single is 1 point, a double 2, a triple 3...
	perfectMultiplier = 2, -- a perfect landing doubles that jump's flip points
	perfectTolerance = math.rad(12),
	-- Infinite only: a point per this many metres of furthest progress. Kept slow on
	-- purpose (sections cleared already pay for distance): flips stay the main score.
	distanceMeters = 100,
	studsPerMeter = 4, -- HUD distance readout and distance points
	landTolerance = math.rad(60), -- landing further off the slope than this ends the run
	flipGrace = math.rad(25), -- a flip counts this far before a full 360
	flameChain = 3, -- white flames around the wheels at this chain size
	chainWindow = 3.0, -- seconds on the ground without a new flip before the chain resets
}

Config.Phase = {
	fillDistance = 400, -- studs of forward progress to fill the meter from empty
	duration = 1.4, -- seconds
	boost = 30, -- speed added when phase starts
	spikeBoost = 8, -- speed added per spike passed while phasing
	giverRadius = 3.2,
}

Config.Shards = {
	pickupRadius = 3.4,
}

Config.Net = {
	snapshotEvery = 6, -- ticks between server snapshots (10 Hz)
	maxInputsPerMessage = 240,
	tickSlack = 30, -- how far ahead of wall clock a client may run, in ticks
	maxQueuedTicks = 600, -- buffered input beyond this invalidates the run
	maxLagSeconds = 5, -- a run this far behind wall clock is ended (stops slow-motion play)
	lagForgiven = 0.1, -- seconds of lag forgiven per second ridden, for phones that stutter
	startCooldown = 0.5,
}

Config.Race = {
	queueWait = 15, -- seconds the queue waits for more racers once two have joined
	-- Too few riders? Recorded runs of real players fill the race up (server/GhostPool).
	ghostFill = 4, -- riders and ghosts together
	ghostRiders = 2, -- with more real riders than this there are no ghosts
	ghostWait = 15, -- seconds you wait for real riders before racing ghosts
	pickedAlone = 0.8, -- seconds after your pick that the map is settled, if you're the only rider
	ghostWaitAlone = 4, -- ...if there's nobody else on the server who could join
	callTime = 20, -- seconds the "join this race" card stays on everyone's screen
	callCooldown = 60, -- at least this long between the calls of two races players start
	autoEvery = 600, -- seconds between the server races that start by themselves
	autoRiders = 3, -- ...which need this many riders on the server
	autoGrace = 60, -- ...and come no sooner than this after there are enough of them
	autoWait = 25, -- ...and leave everyone this long to join
	-- The bonus for winning a race with 3 stars. Only the races that start by themselves pay
	-- it, so autoEvery also limits how much anyone can earn. Never duels or races a player
	-- starts: those could be farmed.
	rewardShards = 20,
	rewardRiders = 3, -- riders who must be at the start
	maxRacers = 8,
	selectTime = 8, -- seconds to pick a map once a race is on
	revealTime = 2.4, -- seconds the picked map is shown before the countdown
	countdown = 4, -- seconds from the map being picked to GO
	afterFirst = 30, -- seconds the others get to finish once someone has
	maxTime = 240, -- a race ends after this many seconds whatever happens
	inviteTime = 30, -- seconds a duel invite stays open
	winXp = 100, -- bonus XP for winning a race (half for second)
	posEvery = 0.1, -- seconds between rider position updates
}

-- "Your streak is waiting" notifications (server/StreakReminder). Off, with no button in the
-- game, until `messageId` is filled in: docs/streak-reminders.md says how to get one. The text
-- lives on the Creator Dashboard and can use {day} and {shards}.
Config.Reminder = {
	messageId = "",
	secret = "REMINDER_KEY", -- name of the Open Cloud key in the game's secrets store
}

Config.Ghost = {
	sampleEvery = 2, -- record one ghost frame every N ticks
	posScale = 20, -- quantisation: 1/20 stud
	angleScale = 1000,
}

return Config
