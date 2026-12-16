--!strict
-- Remote names. The server creates them; both sides look them up through here.

local Net = {}

Net.FOLDER = "Remotes"

Net.Names = {
	RequestStart = "RequestStart", -- client -> server: (levelId)
	Inputs = "Inputs", -- client -> server: (runId, firstTick, inputString)
	RunStarted = "RunStarted", -- server -> client: (runId, levelId)
	Snapshot = "Snapshot", -- server -> client: (runId, BikeState), 10 Hz
	RunResult = "RunResult", -- server -> client: (runId, RunResult)
	Ghost = "Ghost", -- server -> client: (levelId, GhostData?, bestTicks?)
}

return Net
