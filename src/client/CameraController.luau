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
-- Up close behind the main menu, with the ride between the cards. Studs.
local CLOSE_DISTANCE = 24
local CLOSE_X = -0.9 -- where to look, from the ride
local CLOSE_Y = 0.8
local PULL_BACK = 0.9 -- seconds from there to the riding view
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
local near = 0 -- 1 = up close, 0 = the riding view
local holdNear = false -- stay up close until `launch`
local looking: Vector3? = nil -- the middle of the view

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

-- Show the ride up close, until `launch` or `standBack`. These three survive `snap`, which
-- the start of a run calls.
function CameraController.closeUp()
	near, holdNear = 1, true
end

-- Pull back from up close to the riding view as a run begins.
function CameraController.launch()
	near, holdNear = 1, false
end

-- The riding view, right away.
function CameraController.standBack()
	near, holdNear = 0, false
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
	if not holdNear then
		-- Loading the level stalls a frame; don't skip ahead for it.
		near = math.max(0, near - math.min(dt, 1 / 20) / PULL_BACK)
	end
	snapZoom *= math.exp(-SNAP_RATE * dt)
	camera.FieldOfView = fov + snapZoom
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
	if current == nil or (current - target).Magnitude > 220 then
		current = target
	else
		current = current:Lerp(target, 1 - math.exp(-SMOOTHING * dt))
	end
	focus = current
	local sx, sy, roll = Shake.step(shake, dt)
	local kx, ky = Shake.stepKick(shake, dt)
	sx += kx
	sy += ky
	local d, aim = distance, current
	if near > 0 then
		local ease = near * near * (3 - 2 * near)
		d = distance * (CLOSE_DISTANCE / distance) ^ ease -- an even zoom
		aim = current:Lerp(Vector3.new(x + CLOSE_X, y + CLOSE_Y, 0), (distance - d) / (distance - CLOSE_DISTANCE))
	end
	looking = aim
	local eye = aim + Vector3.new(sx, 2 * d / DISTANCE + sy, d)
	camera.CFrame = CFrame.lookAt(eye, aim + Vector3.new(sx, sy, 0)) * CFrame.Angles(0, 0, roll)
end

function CameraController.snap()
	focus = nil
	looking = nil
	distance = DISTANCE
	lower = 0
	snapZoom = 0
	Shake.reset(shake)
end

function CameraController.focusX(): number
	local f = looking
	return if f then f.X else 0
end

function CameraController.focusY(): number
	local f = looking
	return if f then f.Y else 0
end

return CameraController
