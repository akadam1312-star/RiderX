--!strict
-- Client prediction vs. the server's authoritative replay of the same inputs.

local BikeSim = require("../src/shared/BikeSim")
local Config = require("../src/shared/Config")
local LevelRegistry = require("../src/shared/LevelRegistry")
local Prediction = require("../src/shared/Prediction")
local Track = require("../src/shared/Track")

local level = LevelRegistry.get(LevelRegistry.DEFAULT_ID) :: Track.CompiledLevel
local HOLD = BikeSim.INPUT_HOLD

local function check(cond: boolean, msg: string)
	if not cond then
		error(msg, 2)
	end
end

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		error(`{name}: {err}`, 0)
	end
	print(`  ok  {name}`)
end

-- Plays the client and a lagging server side by side. `tamper` lets the server see
-- a different input on one tick, standing in for prediction error.
local function play(lag: number, tamperTick: number?): (Prediction.Predictor, any)
	local client = Prediction.new(level, 300)
	local server = BikeSim.newState(level)
	local sent: { number } = {}
	local frames = 0
	while frames < 60 * 20 do
		frames += 1
		local cs = client.state
		if cs.status == "running" then
			local input = if cs.grounded then HOLD else 0
			Prediction.step(client, input, nil)
			table.insert(sent, input)
		end
		-- Server consumes inputs `lag` ticks behind and snapshots every few ticks.
		local horizon = if client.state.status == "running" then #sent - lag else #sent
		while server.status == "running" and server.tick < horizon do
			local input = sent[server.tick + 1]
			if server.tick + 1 == tamperTick then
				input = 1 - input
			end
			BikeSim.step(server, input, level)
			if server.tick % Config.Net.snapshotEvery == 0 or server.status ~= "running" then
				Prediction.reconcile(client, BikeSim.clone(server))
			end
		end
		if server.status ~= "running" and client.state.status ~= "running" then
			break
		end
	end
	return client, server
end

print("Prediction")

test("no rewinds when client and server agree", function()
	local client, server = play(5, nil)
	check(client.rewinds == 0, `rewinds {client.rewinds}`)
	check(not BikeSim.diverged(client.state, server), "final states differ")
end)

test("a mismatch rewinds to the server and ends in agreement", function()
	local client, server = play(5, 40)
	check(client.rewinds >= 1, "expected a rewind")
	check(not BikeSim.diverged(client.state, server), "client did not converge on server state")
end)
