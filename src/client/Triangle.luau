--!strict
-- Any flat triangle in 3D out of two right-angled WedgeParts, the only triangle Roblox has.

local Triangle = {}

-- Size `one` and `two` so that together they fill the triangle a, b, c, `thick` studs deep.
-- Returns where each goes, or nil for a sliver with no direction to face.
function Triangle.fit(one: BasePart, two: BasePart, a: Vector3, b: Vector3, c: Vector3, thick: number): (CFrame?, CFrame?)
	local ab, ac, bc = b - a, c - a, c - b
	if ab:Cross(ac).Magnitude < 1e-3 then
		return nil, nil
	end
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	-- Put the longest side at the bottom (b to c).
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	one.Size = Vector3.new(thick, height, math.abs(ab:Dot(back)))
	two.Size = Vector3.new(thick, height, math.abs(ac:Dot(back)))
	return CFrame.fromMatrix((a + b) / 2, right, up, back), CFrame.fromMatrix((a + c) / 2, -right, up, -back)
end

return Triangle
