--!strict
-- Inputs travel as a string of digits, one per tick ("0".."3"). Compact and easy to validate.

local InputCodec = {}

function InputCodec.isValid(s: string, maxLen: number): boolean
	return #s > 0 and #s <= maxLen and string.find(s, "^[0-3]+$") ~= nil
end

function InputCodec.at(s: string, i: number): number
	return string.byte(s, i) - 48
end

function InputCodec.encode(input: number): string
	return string.char(48 + input)
end

return InputCodec
