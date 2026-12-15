--!strict
-- Client entry point.

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local RunController = require("./RunController")

RunController.start()
