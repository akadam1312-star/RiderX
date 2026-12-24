--!strict
-- Side-view camera that follows the bike with a little look-ahead.
-- Effects: every hit (shared/Impact) shakes the view, shoves it into the surface and snaps
-- the zoom for a moment; and the field of view widens gently while you're going faster
-- than normal top speed, so phase feels fast without hiding the track ahead.
-- With the player's Reduced Motion setting on, hits don't move the camera.
-- Big heights: the caller passes a wider distance and a downward look (from
-- shared/CameraFrame) and the camera eases out to it, then slowly back in.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraFrame = require(ReplicatedStorage.Shared.CameraFrame)
local Config = require(ReplicatedStorage.Shared.Config)
local Impact = require(ReplicatedStorage.Shared.Impact)
local Shake = require(ReplicatedStorage.Shared.Shake)

local CameraController = {}

local DISTANCE = 80
local LOOK_AHEAD = 16
local HEIGHT = 5
-- For a vertical crop from the middle of the screen (client/Recording): a little further
-- away, so the road ahead still fits.
local VERTICAL_ZOOM = 1.2
local SMOOTHING = 8
local FOV = 45
local FOV_BOOST = 4 -- extra degrees at full phase speed
local FOV_SMOOTHING = 3
local PUNCH_FOV = 28 -- a launch starts this many degrees wider, then rushes in
local PUNCH_RATE = 7 -- how fast it settles (about half a second)
local SNAP_RATE = 6 -- how fast a hit's zoom settles (per second)
local SNAP_MAX = 8 -- degrees
local ZOOM_OUT_RATE = 2.5 -- easing toward a wider view (per second)
local ZOOM_IN_RATE = 1.2 -- and back to normal, slower so it doesn't snap in on landing

local vertical = false
local focus: Vector3? = nil
local shake = Shake.new()
local fov = FOV
local distance = DISTANCE
local lower = 0
local snapZoom = 0 -- degrees added by the last hits, dying away
local punch = 0 -- 1 right after a launch, dying away

-- Something hit: jolt the camera by `r`, shoving it along (dirX, dirY), a unit vector.
function CameraController.impact(r: Impact.Recipe, dirX: number, dirY: number)
	if GuiService.ReducedMotionEnabled then
		return
	end
	Shake.add(shake, r.shake)
	Shake.kick(shake, dirX * r.kick, dirY * r.kick)
	snapZoom = math.clamp(snapZoom + r.zoom, -SNAP_MAX, SNAP_MAX)
end

-- A plain jolt with no direction, for moments on screen rather than in the world (the
-- infinite end screen). 0.1 is a nudge, 0.4 a big moment.
function CameraController.shake(amount: number)
	if GuiService.ReducedMotionEnabled then
		return
	end
	Shake.add(shake, amount)
end

function CameraController.setVertical(on: boolean)
	vertical = on
end

-- Rush in on the bike as a run begins. Survives `snap`, which the start of a run calls.
function CameraController.launch()
	punch = 1
end

-- `speed` is the bike's speed; above the normal cap the view widens a little.
-- `wantDistance` / `wantLower` pull the view back and look below the bike.
function CameraController.update(
	x: number,
	y: number,
	dt: number,
	speed: number?,
	wantDistance: number?,
	wantLower: number?
)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local over = math.clamp(
		((speed or 0) - Config.Physics.maxSpeed) / (Config.Physics.phaseMaxSpeed - Config.Physics.maxSpeed),
		0,
		1
	)
	fov += (FOV + FOV_BOOST * over - fov) * (1 - math.exp(-FOV_SMOOTHING * dt))
	punch *= math.exp(-PUNCH_RATE * dt)
	snapZoom *= math.exp(-SNAP_RATE * dt)
	camera.FieldOfView = fov + PUNCH_FOV * punch + snapZoom
	local wantD = wantDistance or DISTANCE
	if vertical then
		-- The widest views are as far as the scenery is drawn, so those stay as they are.
		wantD = math.max(wantD, math.min(wantD * VERTICAL_ZOOM, CameraFrame.MAX_DISTANCE))
	end
	local rate = if wantD > distance then ZOOM_OUT_RATE else ZOOM_IN_RATE
	local k = 1 - math.exp(-rate * dt)
	distance += (wantD - distance) * k
	lower += ((wantLower or 0) - lower) * k
	local target = Vector3.new(x + LOOK_AHEAD, y + HEIGHT - lower, 0)
	local current = focus
	if current == nil or (current - target).Magnitude > 80 then
		current = target
	else
		current = current:Lerp(target, 1 - math.exp(-SMOOTHING * dt))
	end
	focus = current
	local sx, sy, roll = Shake.step(shake, dt)
	local kx, ky = Shake.stepKick(shake, dt)
	sx += kx
	sy += ky
	local eye = current + Vector3.new(sx, 2 + sy, distance)
	camera.CFrame = CFrame.lookAt(eye, current + Vector3.new(sx, sy, 0)) * CFrame.Angles(0, 0, roll)
end

function CameraController.snap()
	focus = nil
	distance = DISTANCE
	lower = 0
	snapZoom = 0
	Shake.reset(shake)
end

function CameraController.focusX(): number
	local f = focus
	return if f then f.X else 0
end

function CameraController.focusY(): number
	local f = focus
	return if f then f.Y else 0
end

return CameraController
