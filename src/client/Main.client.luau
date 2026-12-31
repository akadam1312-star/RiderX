--!strict
-- Client entry point.

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Players = game:GetService("Players")

local ClickLog = require("./ClickLog")
local RunController = require("./RunController")
local TextOutline = require("./TextOutline")

-- Screen text lives in PlayerGui, in-world text (finish sign, name tags) in the workspace.
TextOutline.watch(Players.LocalPlayer:WaitForChild("PlayerGui"), true)
TextOutline.watch(workspace)

RunController.start()
ClickLog.start(Players.LocalPlayer:WaitForChild("PlayerGui"))
