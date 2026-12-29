--!strict
-- A small line drawing of a level for the map select: the stretch of it with the most
-- going on, cut out as a few lines and circles. Worked out from the level itself, so a new
-- level gets its drawing for free. Pure geometry; client/MapSelectUi puts it on screen.
--
-- Everything is cut to the frame here instead of being clipped on screen, because Roblox
-- doesn't clip turned elements.

local Curve = require("./Curve")
local Track = require("./Track")
local Types = require("./Types")

export type Role = "ground" | "mover" | "crumble" | "hazard" | "spike" | "bar" | "zone"
-- Positions are shares of the frame (0..1, y down), lengths are shares of its width.
export type Line = { x: number, y: number, length: number, angle: number, role: Role } -- centre, degrees
export type Circle = { x: number, y: number, r: number, role: Role }
export type Sketch = { lines: { Line }, circles: { Circle } }
type Rect = { x0: number, y0: number, x1: number, y1: number }

local MapSketch = {}

MapSketch.ASPECT = 1.8 -- width / height
MapSketch.MAX_PARTS = 60 -- screen elements one drawing may cost (tests/MapSelect.spec)

local TAU = 2 * math.pi
local WIDTH = 200 -- studs across, unless FRAMES says otherwise
local STEP = 20
local STRAIGHT = 0.07 -- radians: pieces that bend less than this are drawn as one line

-- Levels whose best side the search below can't see: the frame's left and right end.
local FRAMES: { [string]: { x0: number, x1: number } } = {
	level03 = { x0 = 940, x1 = 1220 }, -- the biggest jump
	level04 = { x0 = 590, x1 = 840 }, -- both lifts and the ground on either side
	level05 = { x0 = 450, x1 = 740 },
	level06 = { x0 = 340, x1 = 680 },
	level15 = { x0 = 420, x1 = 1320 }, -- the whole climb and the drop
	level16 = { x0 = 540, x1 = 1040 },
	level17 = { x0 = 1740, x1 = 1980 }, -- two orbiting bars and a loop
	level18 = { x0 = 110, x1 = 370 }, -- a whole zone
	level20 = { x0 = 1620, x1 = 1980 },
	level22 = { x0 = 1560, x1 = 2260 }, -- the longest fall
	level26 = { x0 = 1340, x1 = 1740 },
	level27 = { x0 = 1040, x1 = 1420 },
	level28 = { x0 = 520, x1 = 800 }, -- discs
	level29 = { x0 = 2160, x1 = 2560 }, -- saws and a loop
	level30 = { x0 = 2250, x1 = 3150 }, -- the summit
}

-- Things worth showing, and how much each counts when looking for the best stretch.
local function features(def: Types.LevelDef): { { x: number, y: number, weight: number } }
	local out = {}
	local function add(x: number, y: number, weight: number)
		table.insert(out, { x = x, y = y, weight = weight })
	end
	for _, s in def.spikes do
		add(s.x, s.y, 0.6)
	end
	for _, o in def.obstacles or {} do
		add(o.x, o.y, 2)
	end
	for _, r in def.rotors or {} do
		add(r.x, r.y, 2)
	end
	for _, c in def.circles or {} do
		add(c.x, c.y, 2)
	end
	for _, l in def.loops or {} do
		add(l.x, l.y + l.r, 4)
	end
	for _, g in def.gadgets or {} do
		if g.kind == "bouncer" or g.kind == "booster" then
			add((g.x0 + g.x1) / 2, g.y, 2.5)
		else
			add(g.x, g.y, 2.5)
		end
	end
	for _, m in def.movers or {} do
		local a, b = m.points[1], m.points[#m.points]
		add((a.x + b.x) / 2, (a.y + b.y) / 2, 1.5)
	end
	for _, c in def.curves or {} do
		add(c.x, c.y, 2.5)
	end
	for _, z in def.zones or {} do
		add((z.x0 + z.x1) / 2, (z.y0 + z.y1) / 2, 2)
	end
	for _, c in def.crumbles or {} do
		add((c.x0 + c.x1) / 2, (c.y0 + c.y1) / 2, 0.12)
	end
	return out
end

-- The stretch of `level` the drawing shows.
function MapSketch.frame(level: Track.CompiledLevel): Rect
	local def = level.def
	local fixed = FRAMES[def.id]
	local x0 = def.startX
	local width = WIDTH
	local things = features(def)
	if fixed then
		x0, width = fixed.x0, fixed.x1 - fixed.x0
	else
		local best = -math.huge
		for at = def.startX, def.finishX - WIDTH, STEP do
			local score, low, high = 0, math.huge, -math.huge
			for _, f in things do
				-- Whatever is near the middle counts most.
				local off = math.abs(f.x - at - WIDTH / 2) / (WIDTH / 2)
				if off < 0.9 then
					score += f.weight * (1.2 - off)
				end
			end
			for x = at, at + WIDTH, STEP do
				local y = Track.heightAt(level, x, 0)
				if y then
					low, high = math.min(low, y), math.max(high, y)
				end
			end
			if high > low then
				-- Hilly ground breaks ties and carries the levels that are all ground.
				score += math.min(high - low, WIDTH / MapSketch.ASPECT) / 40
			end
			if score > best then
				best, x0 = score, at
			end
		end
	end
	-- Up and down: the middle of what's there.
	local low, high = math.huge, -math.huge
	local function see(y: number)
		low, high = math.min(low, y), math.max(high, y)
	end
	for x = x0, x0 + width, 5 do
		local y = Track.heightAt(level, x, 0)
		if y then
			see(y)
		end
	end
	for _, f in things do
		if f.x > x0 and f.x < x0 + width then
			see(f.y)
		end
	end
	for _, z in def.zones or {} do
		if z.x0 > x0 and z.x1 < x0 + width then
			see(z.y0)
			see(z.y1)
		end
	end
	local middle = if high >= low then (low + high) / 2 else 0
	local half = width / MapSketch.ASPECT / 2
	return { x0 = x0, y0 = middle - half, x1 = x0 + width, y1 = middle + half }
end

-- The part of a-b inside the frame, or nil.
local function cut(r: Rect, ax: number, ay: number, bx: number, by: number): (number?, number, number, number)
	local dx, dy = bx - ax, by - ay
	local from, to = 0, 1
	for _, side in { { -dx, ax - r.x0 }, { dx, r.x1 - ax }, { -dy, ay - r.y0 }, { dy, r.y1 - ay } } do
		local p, q = side[1], side[2]
		if p == 0 then
			if q < 0 then
				return nil, 0, 0, 0
			end
		elseif p < 0 then
			from = math.max(from, q / p)
		else
			to = math.min(to, q / p)
		end
	end
	if from >= to then
		return nil, 0, 0, 0
	end
	return ax + dx * from, ay + dy * from, ax + dx * to, ay + dy * to
end

function MapSketch.draw(level: Track.CompiledLevel): Sketch
	local def = level.def
	local r = MapSketch.frame(level)
	local width, height = r.x1 - r.x0, r.y1 - r.y0
	local out: Sketch = { lines = {}, circles = {} }

	local function line(ax: number, ay: number, bx: number, by: number, role: Role)
		local x0, y0, x1, y1 = cut(r, ax, ay, bx, by)
		if x0 then
			table.insert(out.lines, {
				x = ((x0 + x1) / 2 - r.x0) / width,
				y = (r.y1 - (y0 + y1) / 2) / height,
				length = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) / width,
				angle = -math.deg(math.atan2(y1 - y0, x1 - x0)),
				role = role,
			})
		end
	end
	-- Joined points, with nearly straight runs drawn as one line.
	local function path(points: { Types.Vec2 }, role: Role)
		local a = points[1]
		local bend: number? = nil
		for i = 2, #points do
			local before, p = points[i - 1], points[i]
			local angle = math.atan2(p.y - before.y, p.x - before.x)
			local start = bend
			if start and math.abs((angle - start + math.pi) % TAU - math.pi) > STRAIGHT then
				line(a.x, a.y, before.x, before.y, role)
				a = before
				bend = angle
			elseif not start then
				bend = angle
			end
		end
		local last = points[#points]
		line(a.x, a.y, last.x, last.y, role)
	end
	local function circle(x: number, y: number, radius: number, role: Role)
		if x - radius >= r.x0 and x + radius <= r.x1 and y - radius >= r.y0 and y + radius <= r.y1 then
			table.insert(out.circles, { x = (x - r.x0) / width, y = (r.y1 - y) / height, r = radius / width, role = role })
			return
		end
		local points = {}
		for i = 0, 14 do
			local a = TAU * i / 14
			table.insert(points, { x = x + radius * math.cos(a), y = y + radius * math.sin(a) })
		end
		path(points, role)
	end
	local function outline(corners: { Types.Vec2 }, role: Role)
		for i, c in corners do
			local n = corners[i % #corners + 1]
			line(c.x, c.y, n.x, n.y, role)
		end
	end

	for _, z in def.zones or {} do
		outline({ { x = z.x0, y = z.y0 }, { x = z.x1, y = z.y0 }, { x = z.x1, y = z.y1 }, { x = z.x0, y = z.y1 } }, "zone")
	end
	for _, p in def.pits or {} do
		line(p.x0, p.y, p.x1, p.y, "spike")
	end
	for _, piece in def.pieces do
		path(piece, "ground")
	end
	for _, c in level.curves do
		path(Curve.sample(c, 6), "ground")
	end
	for _, l in def.loops or {} do
		circle(l.x, l.y + l.r, l.r, "ground")
	end
	-- Planks that touch are one bridge.
	local bridge: { Types.Vec2 } = {}
	for _, c in def.crumbles or {} do
		local last = bridge[#bridge]
		if last and (math.abs(last.x - c.x0) > 1 or math.abs(last.y - c.y0) > 1) then
			path(bridge, "crumble")
			bridge = {}
		end
		if #bridge == 0 then
			table.insert(bridge, { x = c.x0, y = c.y0 })
		end
		table.insert(bridge, { x = c.x1, y = c.y1 })
	end
	if #bridge > 1 then
		path(bridge, "crumble")
	end
	for _, m in def.movers or {} do
		path(m.points, "mover")
	end
	for _, c in def.circles or {} do
		circle(c.x, c.y, c.r, "mover")
	end
	for _, g in def.gadgets or {} do
		if g.kind == "cannon" then
			line(g.x, g.y, g.x + 9 * math.cos((g.from + g.to) / 2), g.y + 9 * math.sin((g.from + g.to) / 2), "zone")
		elseif g.kind == "rope" then
			line(g.x, g.y, g.x, g.y - 14, "zone")
		elseif g.kind == "bouncer" or g.kind == "booster" then
			line(g.x0, g.y, g.x1, g.y, "zone")
		elseif g.kind == "portal" then
			circle(g.x, g.y, g.r, "zone")
			circle(g.toX, g.toY, g.r, "zone")
		end
	end
	for _, ro in def.rotors or {} do
		outline(Track.rotorCorners(ro, 0), if ro.spiked then "hazard" else "mover")
	end
	for _, s in def.spikes do
		line(s.x - s.w / 2, s.y, s.x, s.y + s.h, "spike")
		line(s.x, s.y + s.h, s.x + s.w / 2, s.y, "spike")
	end
	for _, o in def.obstacles or {} do
		local x, y, angle = Track.obstaclePose(o, 0)
		local c, s = math.cos(angle), math.sin(angle)
		local orbit = o.orbit
		if orbit then
			circle(o.x, o.y, orbit.r, "zone") -- the ring it goes round
		end
		if o.kind == "saw" then
			circle(x, y, o.hx, "hazard")
		elseif o.kind == "bar" then
			line(x - o.hx * c, y - o.hx * s, x + o.hx * c, y + o.hx * s, "bar")
		else
			local corners = {}
			for _, k in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
				local hx, hy = k[1] * o.hx, k[2] * o.hy
				table.insert(corners, { x = x + hx * c - hy * s, y = y + hx * s + hy * c })
			end
			outline(corners, "hazard")
		end
	end
	return out
end

return MapSketch
