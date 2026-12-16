--!strict
-- The other racers: a see-through bike per rider with their name over it, moved to the
-- positions the server sends (10 times a second) and smoothed in between.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BikeSim = require(ReplicatedStorage.Shared.BikeSim)
local BikeView = require("./BikeView")
local Theme = require("./Theme")
local Types = require(ReplicatedStorage.Shared.Types)

type Rider = {
	view: BikeView.BikeView,
	tag: BillboardGui,
	x: number,
	y: number,
	angle: number,
	target: Types.RiderPos,
	seen: number,
}

local RaceView = {}

local riders: { [number]: Rider } = {}
local SMOOTH = 12
local STALE = 1.5 -- seconds without an update before a rider is hidden

local function nameTag(view: BikeView.BikeView, name: string): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 26)
	gui.StudsOffset = Vector3.new(0, 4, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = view.parts[1]
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Theme.text
	label.TextTransparency = 0.2
	label.Text = name
	label.Parent = gui
	gui.Parent = view.model
	return gui
end

local function remove(id: number)
	local r = riders[id]
	if r then
		BikeView.destroy(r.view)
		riders[id] = nil
	end
end

-- New positions from the server.
function RaceView.set(list: { Types.RiderPos })
	local me = Players.LocalPlayer.UserId
	local now = os.clock()
	for _, pos in list do
		if pos.id ~= me then
			local r = riders[pos.id]
			if r and r.view.vehicleId ~= pos.vehicle then
				remove(pos.id)
				r = nil
			end
			if not r then
				local view = BikeView.new(true, pos.vehicle)
				r = {
					view = view,
					tag = nameTag(view, pos.name),
					x = pos.x,
					y = pos.y,
					angle = pos.angle,
					target = pos,
					seen = now,
				}
				riders[pos.id] = r
			end
			local rider = r :: Rider
			-- A big jump means they crashed and restarted: snap instead of sliding.
			if math.abs(pos.x - rider.x) > 60 then
				rider.x, rider.y, rider.angle = pos.x, pos.y, pos.angle
			end
			rider.target = pos
			rider.seen = now
		end
	end
end

function RaceView.render(dt: number)
	local now = os.clock()
	local k = 1 - math.exp(-SMOOTH * dt)
	for id, r in riders do
		if now - r.seen > STALE then
			BikeView.setVisible(r.view, false)
		else
			local t = r.target
			r.x += (t.x - r.x) * k
			r.y += (t.y - r.y) * k
			r.angle += BikeSim.wrapAngle(t.angle - r.angle) * k
			BikeView.setVisible(r.view, true)
			BikeView.update(r.view, r.x, r.y, r.angle, 0, t.phasing, dt)
		end
	end
end

function RaceView.clear()
	for id in riders do
		remove(id)
	end
end

return RaceView
