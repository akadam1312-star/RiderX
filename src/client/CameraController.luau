--!strict
-- Side-view camera that follows the bike with a little look-ahead.
-- Effects: a small shake on hard landings and crashes (shared/Shake), and a gentle
-- field-of-view widen while you're going faster than normal top speed, so phase
-- feels fast without hiding the track ahead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Shake = require(ReplicatedStorage.Shared.Shake)

local CameraController = {}

local DISTANCE = 80
local LOOK_AHEAD = 16
local HEIGHT = 5
local SMOOTHING = 8
local FOV = 45
local FOV_BOOST = 4 -- extra degrees at full phase speed
local FOV_SMOOTHING = 3

local focus: Vector3? = nil
local shake = Shake.new()
local fov = FOV

-- Jolt the camera (0.1 nudge, 0.3 hard landing, 0.6 crash).
function CameraController.shake(amount: number)
	Shake.add(shake, amount)
end

-- `speed` is the bike's speed; above the normal cap the view widens a little.
function CameraController.update(x: number, y: number, dt: number, speed: number?)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local over = math.clamp(
		((speed or 0) - Config.Physics.maxSpeed) / (Config.Physics.phaseMaxSpeed - Config.Physics.maxSpeed),
		0,
		1
	)
	fov += (FOV + FOV_BOOST * over - fov) * (1 - math.exp(-FOV_SMOOTHING * dt))
	camera.FieldOfView = fov
	local target = Vector3.new(x + LOOK_AHEAD, y + HEIGHT, 0)
	local current = focus
	if current == nil or (current - target).Magnitude > 80 then
		current = target
	else
		current = current:Lerp(target, 1 - math.exp(-SMOOTHING * dt))
	end
	focus = current
	local sx, sy, roll = Shake.step(shake, dt)
	local eye = current + Vector3.new(sx, 2 + sy, DISTANCE)
	camera.CFrame = CFrame.lookAt(eye, current + Vector3.new(sx, sy, 0)) * CFrame.Angles(0, 0, roll)
end

function CameraController.snap()
	focus = nil
	Shake.reset(shake)
end

function CameraController.focusX(): number
	local f = focus
	return if f then f.X else 0
end

return CameraController
