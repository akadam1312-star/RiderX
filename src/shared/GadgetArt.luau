--!strict
-- What the gadgets on the track look like (shared/Gadgets), in the same flat pieces as
-- shared/LevelArt. client/GadgetView makes the parts and moves them. Cosmetic only.

local LevelArt = require("./LevelArt")

type Piece = LevelArt.Piece
local box, disc, line = LevelArt.make.box, LevelArt.make.disc, LevelArt.make.line

local GadgetArt = {}

GadgetArt.MUZZLE = 8 -- from a cannon's pivot to the end of its barrel

-- The barrel, pointing along +x from its pivot. Drawn in front of the bike inside it.
function GadgetArt.barrel(): { Piece }
	local out: { Piece } = {}
	local m = GadgetArt.MUZZLE
	table.insert(out, disc(-2.4, 0, 3.5, { tone = "deep", z = 1.9, d = 0.5 }))
	table.insert(out, disc(-2.4, 0, 2.9, { tone = "dark", z = 1.95, d = 0.5 }))
	table.insert(out, box((m - 2.4) / 2, 0, m + 2.4, 6.2, 0, { tone = "deep", z = 1.9, d = 0.5 }))
	table.insert(out, box((m - 2.4) / 2, 0, m + 2.4, 5.4, 0, { tone = "dark", z = 1.95, d = 0.5 }))
	-- Bands round it, brightest at the mouth.
	table.insert(out, box(m - 0.5, 0, 1.2, 7.2, 0, { tone = "main", z = 2, d = 0.6 }))
	table.insert(out, box(m - 0.1, 0, 0.35, 7.2, 0, { tone = "pale", z = 2.05, d = 0.6 }))
	table.insert(out, box(m - 3.6, 0, 0.5, 6.2, 0, { tone = "main", z = 2, d = 0.55, detail = true }))
	table.insert(out, box(0.4, 0, 0.5, 6.2, 0, { tone = "main", z = 2, d = 0.55, detail = true }))
	table.insert(out, disc(0, 0, 1.3, { tone = "main", z = 2.1, d = 0.5 }))
	table.insert(out, disc(0, 0, 0.8, { tone = "dark", z = 2.15, d = 0.5 }))
	return out
end

-- The carriage under it, about the pivot.
function GadgetArt.carriage(): { Piece }
	local out: { Piece } = {}
	table.insert(out, line(0, 0, -3.4, -5.4, 0.9, { tone = "deep", z = -1.8, d = 0.4 }))
	table.insert(out, line(0, 0, 3.4, -5.4, 0.9, { tone = "deep", z = -1.8, d = 0.4 }))
	table.insert(out, box(0, -5.6, 9, 0.7, 0, { tone = "main", z = -1.8, d = 0.5 }))
	return out
end

-- The point a rope hangs from.
function GadgetArt.anchor(): { Piece }
	local out: { Piece } = {}
	table.insert(out, disc(0, 0, 2.6, { tone = "main", z = -1.2, alpha = 0.14, detail = true }))
	table.insert(out, disc(0, 0, 1.4, { tone = "main", z = -0.6, d = 0.4 }))
	table.insert(out, disc(0, 0, 0.95, { tone = "dark", z = -0.55, d = 0.4 }))
	table.insert(out, disc(0, 0, 0.45, { tone = "pale", z = -0.5, d = 0.4 }))
	return out
end

-- What you hold on to, at the end of a rope.
function GadgetArt.grip(): { Piece }
	return {
		disc(0, 0, 0.75, { tone = "main", z = -0.6, d = 0.4 }),
		disc(0, 0, 0.4, { tone = "pale", z = -0.55, d = 0.4 }),
	}
end

-- A trampoline `len` long, its mat at y 0 from x 0.
function GadgetArt.trampoline(len: number): { Piece }
	local out: { Piece } = {}
	table.insert(out, box(len / 2, -0.22, len, 0.45, 0, { tone = "crest", d = 3 }))
	table.insert(out, box(len / 2, -0.75, len - 0.6, 0.6, 0, { tone = "main", d = 2.8 }))
	return out
end

-- What holds it up, which stays put when the mat gives.
function GadgetArt.springs(len: number): { Piece }
	local out: { Piece } = {}
	table.insert(out, box(len / 2, -5, len - 2, 0.8, 0, { tone = "deep", z = -0.2, d = 2.4 }))
	local n = math.max(2, math.floor(len / 9))
	for i = 1, n do
		local x = (i - 0.5) / n * len
		-- One zigzag each.
		table.insert(out, line(x - 1.1, -4.7, x + 1.1, -3.3, 0.35, { tone = "lit", z = -0.2, d = 0.5 }))
		table.insert(out, line(x + 1.1, -3.3, x - 1.1, -1.9, 0.35, { tone = "lit", z = -0.2, d = 0.5 }))
		table.insert(out, line(x - 1.1, -1.9, x + 1.1, -0.8, 0.35, { tone = "lit", z = -0.2, d = 0.5 }))
	end
	return out
end

-- Glowing road for a boost strip, on top of the real one.
function GadgetArt.strip(len: number): { Piece }
	return {
		box(len / 2, -0.1, len, 0.3, 0, { tone = "pale", d = 3.2 }),
		box(len / 2, 3, len, 6, 0, { tone = "main", z = -1.7, alpha = 0.12, detail = true }),
	}
end

-- One chevron pointing along +x.
function GadgetArt.chevron(size: number): { Piece }
	return {
		line(-0.5 * size, 0.8 * size, 0.4 * size, 0, 0.34 * size, { tone = "lit", z = -1.5, d = 0.2 }),
		line(-0.5 * size, -0.8 * size, 0.4 * size, 0, 0.34 * size, { tone = "lit", z = -1.5, d = 0.2 }),
	}
end

-- A portal's ring, in arcs so you can see it turn, and the dark inside it.
function GadgetArt.ring(r: number): { Piece }
	local out: { Piece } = {}
	local arcs = 3
	-- A second, thinner set further in, trailing the first like a whirlpool.
	for turn, size in { 1, 0.68, 0.4 } do
		local n = if turn == 1 then 8 else 5
		for arc = 0, arcs - 1 do
			for i = 1, n do
				local a = (arc + (i - 0.5) / n * 0.9 / turn) / arcs * 2 * math.pi - 0.5 * (turn - 1)
				local thick = (0.35 + 0.65 * i / n) / turn
				local len = 0.9 / turn / arcs / n * 2 * math.pi * r * size + 0.12
				local tone: LevelArt.Tone = if turn > 1 then "deep" elseif i > n - 2 then "pale" else "main"
				table.insert(out, box(math.cos(a) * r * size, math.sin(a) * r * size, len, thick, a + math.pi / 2, {
					tone = tone,
					z = -1.6 - 0.1 * turn,
					d = 0.4,
					detail = turn == 3,
				}))
			end
		end
	end
	return out
end

function GadgetArt.hole(r: number): { Piece }
	return {
		disc(0, 0, r, { tone = "dark", z = -2.4, alpha = 0.88 }),
		disc(0, 0, r * 1.25, { tone = "main", z = -2.8, alpha = 0.12, detail = true }),
	}
end

return GadgetArt
