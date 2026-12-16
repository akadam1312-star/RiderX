--!strict
-- Side-view camera that follows the bike with a little look-ahead.

local CameraController = {}

local DISTANCE = 80
local LOOK_AHEAD = 16
local HEIGHT = 5
local SMOOTHING = 8

local focus: Vector3? = nil

function CameraController.update(x: number, y: number, dt: number)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 45
	local target = Vector3.new(x + LOOK_AHEAD, y + HEIGHT, 0)
	local current = focus
	if current == nil or (current - target).Magnitude > 80 then
		current = target
	else
		current = current:Lerp(target, 1 - math.exp(-SMOOTHING * dt))
	end
	focus = current
	camera.CFrame = CFrame.lookAt(current + Vector3.new(0, 2, DISTANCE), current)
end

function CameraController.snap()
	focus = nil
end

function CameraController.focusX(): number
	local f = focus
	return if f then f.X else 0
end

return CameraController
