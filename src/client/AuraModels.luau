--!strict
-- The shapes of the legendaries' auras (shared/AuraShapes) as MeshParts to clone. Each is made
-- once, the first time a ride needs it. Until then, and where Roblox won't let a game make
-- meshes, there is nothing to clone and client/BikeView does without or uses a plain part.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AuraShapes = require(ReplicatedStorage.Shared.AuraShapes)
local RideModels = require("./RideModels")

local AuraModels = {}

local templates: { [string]: MeshPart } = {}
local asked: { [string]: boolean } = {}
local waiting: { AuraShapes.Name } = {}
local working = false
local blocked = false -- meshes aren't allowed here

-- A part of this shape, or nil if it hasn't been made (yet).
function AuraModels.get(name: string): MeshPart?
	return templates[name]
end

function AuraModels.load(name: string)
	if asked[name] or blocked then
		return
	end
	asked[name] = true
	table.insert(waiting, name :: AuraShapes.Name)
	if working then
		return
	end
	working = true
	task.spawn(function()
		while #waiting > 0 and not blocked do
			local next = table.remove(waiting, 1) :: AuraShapes.Name
			local ok, result = pcall(function(): MeshPart
				return RideModels.makePart(AuraShapes.get(next).mesh, function() end)
			end)
			if ok then
				RideModels.dress(result)
				local size = AuraShapes.get(next).size
				result.Size = Vector3.new(size[1], size[2], size[3])
				templates[next] = result
			else
				blocked = true
			end
			task.wait() -- one a frame
		end
		working = false
	end)
end

return AuraModels
