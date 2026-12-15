--!strict
-- Nav: a walk grid for Last Bastion's giants, built once per map by probing the town, plus a
-- flow field toward the soldiers.
--
-- Every `spacing` studs there is a node if a giant fits there (nothing solid at knee to head
-- height). Neighbors (8 directions) are linked when nothing blocks the walk between them.
-- Closed gates block nodes and links only until they open, so the grid knows which districts
-- the horde can reach. The flow field is a Dijkstra fill from every soldier's node; a giant
-- walks downhill along it.
local Nav = {}

export type Grid = {
	min: Vector2,
	spacing: number,
	cols: number,
	rows: number,
	ground: { number }, -- node -> ground height (NaN when there's no node)
	open: { boolean }, -- node usable now
	gateOf: { [number]: string }, -- node blocked only by this gate
	links: { [number]: true | string }, -- (node - 1) * 8 + dir -> true (open) or a gate id
	distance: { number }, -- the last flow field
}

-- Neighbor offsets and their costs (straight 10, diagonal 14).
local DX = { 1, -1, 0, 0, 1, 1, -1, -1 }
local DZ = { 0, 0, 1, -1, 1, -1, 1, -1 }
local COST = { 10, 10, 10, 10, 14, 14, 14, 14 }
Nav.DX, Nav.DZ = DX, DZ

local INF = math.huge
local KNEE = 3 -- probe heights above the ground
local CLEAR_HEIGHT = 6

function Nav.index(grid: Grid, col: number, row: number): number
	return (row - 1) * grid.cols + col
end

function Nav.position(grid: Grid, node: number): Vector3
	local col = (node - 1) % grid.cols + 1
	local row = (node - 1) // grid.cols + 1
	return Vector3.new(
		grid.min.X + (col - 1) * grid.spacing,
		grid.ground[node],
		grid.min.Y + (row - 1) * grid.spacing
	)
end

-- The node under a point (or nil off the grid).
function Nav.nodeAt(grid: Grid, position: Vector3): number?
	local col = math.floor((position.X - grid.min.X) / grid.spacing + 0.5) + 1
	local row = math.floor((position.Z - grid.min.Y) / grid.spacing + 0.5) + 1
	if col < 1 or row < 1 or col > grid.cols or row > grid.rows then
		return nil
	end
	return Nav.index(grid, col, row)
end

-- The closest usable node to a point, searching `radius` cells around it.
function Nav.nearestOpen(grid: Grid, position: Vector3, radius: number): number?
	local col = math.floor((position.X - grid.min.X) / grid.spacing + 0.5) + 1
	local row = math.floor((position.Z - grid.min.Y) / grid.spacing + 0.5) + 1
	local best: number? = nil
	local bestDistance = INF
	for dr = -radius, radius do
		for dc = -radius, radius do
			local c, r = col + dc, row + dr
			if c >= 1 and r >= 1 and c <= grid.cols and r <= grid.rows then
				local node = Nav.index(grid, c, r)
				if grid.open[node] then
					local d = dc * dc + dr * dr
					if d < bestDistance then
						best, bestDistance = node, d
					end
				end
			end
		end
	end
	return best
end

local function neighbor(grid: Grid, node: number, dir: number): number?
	local col = (node - 1) % grid.cols + 1 + DX[dir]
	local row = (node - 1) // grid.cols + 1 + DZ[dir]
	if col < 1 or row < 1 or col > grid.cols or row > grid.rows then
		return nil
	end
	return Nav.index(grid, col, row)
end
Nav.neighbor = neighbor

local function linkOpen(grid: Grid, node: number, dir: number): boolean
	return grid.links[(node - 1) * 8 + dir] == true
end
Nav.linkOpen = linkOpen

-- The height of solid ground under `origin` (looking `depth` studs down), skipping parts you
-- can walk through (signs, planks, glows). nil when there is none.
function Nav.groundY(origin: Vector3, depth: number, params: RaycastParams): number?
	local from = origin
	local left = depth
	for _ = 1, 6 do
		local hit = workspace:Raycast(from, Vector3.new(0, -left, 0), params)
		if not hit then
			return nil
		end
		local part = hit.Instance
		if not part:IsA("BasePart") or part.CanCollide then
			return hit.Position.Y
		end
		left -= from.Y - hit.Position.Y + 0.05
		from = hit.Position - Vector3.new(0, 0.05, 0)
		if left <= 0 then
			return nil
		end
	end
	return nil
end

-- Builds the grid by probing the world. `gateParts` maps a gate id to the parts that make up
-- its closed leaves; `include` is what can block (the map model), so giants, soldiers and
-- effects never do.
function Nav.build(
	min: Vector2,
	max: Vector2,
	spacing: number,
	gateParts: { [string]: { BasePart } },
	include: { Instance }
): Grid
	local cols = math.floor((max.X - min.X) / spacing) + 1
	local rows = math.floor((max.Y - min.Y) / spacing) + 1
	local grid: Grid = {
		min = min,
		spacing = spacing,
		cols = cols,
		rows = rows,
		ground = {},
		open = {},
		gateOf = {},
		links = {},
		distance = {},
	}
	local gateByPart: { [BasePart]: string } = {}
	local allGateParts: { Instance } = {}
	for id, parts in gateParts do
		for _, part in parts do
			gateByPart[part] = id
			table.insert(allGateParts, part)
		end
	end

	-- Rays and boxes respect CanCollide: invisible blockers (wards, the barricade blockers) and
	-- walk-through decorations are skipped, so only what really stands in a giant's way counts.
	local groundParams = RaycastParams.new()
	groundParams.FilterType = Enum.RaycastFilterType.Include
	groundParams.FilterDescendantsInstances = include
	groundParams.IgnoreWater = true

	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = include

	local linkParams = RaycastParams.new()
	linkParams.FilterType = Enum.RaycastFilterType.Include
	linkParams.FilterDescendantsInstances = include
	linkParams.IgnoreWater = true
	linkParams.RespectCanCollide = true

	-- The same, but gate leaves don't count (is a link blocked only by a gate?).
	local gateless = RaycastParams.new()
	gateless.FilterType = Enum.RaycastFilterType.Include
	gateless.FilterDescendantsInstances = include
	gateless.IgnoreWater = true
	gateless.RespectCanCollide = true
	local savedCollide: { [BasePart]: boolean } = {}

	local box = Vector3.new(spacing * 0.6, CLEAR_HEIGHT, spacing * 0.6)
	for row = 1, rows do
		for col = 1, cols do
			local node = (row - 1) * cols + col
			local x = min.X + (col - 1) * spacing
			local z = min.Y + (row - 1) * spacing
			local y = Nav.groundY(Vector3.new(x, 8, z), 24, groundParams) or 0
			grid.ground[node] = y
			local parts =
				workspace:GetPartBoundsInBox(CFrame.new(x, y + 1 + CLEAR_HEIGHT / 2, z), box, overlap)
			local gate: string? = nil
			local blocked = false
			for _, part in parts do
				local g = gateByPart[part]
				if g then
					gate = g
				elseif part.CanCollide then
					blocked = true
					break
				end
			end
			if blocked then
				grid.open[node] = false
			elseif gate then
				grid.open[node] = false
				grid.gateOf[node] = gate
			else
				grid.open[node] = true
			end
		end
	end

	-- Links: a ray at knee height between the two nodes. Diagonals also need both corners.
	-- A link whose ray hit a gate leaf is checked again below with the gates passable.
	local pendingGateLinks: { [number]: string } = {}
	local function maybeNode(node: number): boolean
		return grid.open[node] or grid.gateOf[node] ~= nil
	end
	for node = 1, cols * rows do
		if not maybeNode(node) then
			continue
		end
		local from = Nav.position(grid, node) + Vector3.new(0, KNEE, 0)
		for dir = 1, 8 do
			local other = neighbor(grid, node, dir)
			if not other or not maybeNode(other) then
				continue
			end
			if math.abs(grid.ground[other] - grid.ground[node]) > 4 then
				continue
			end
			local to = Nav.position(grid, other) + Vector3.new(0, KNEE, 0)
			local hit = workspace:Raycast(from, to - from, linkParams)
			local key = (node - 1) * 8 + dir
			if not hit then
				local gate = grid.gateOf[node] or grid.gateOf[other]
				grid.links[key] = if gate then gate else true
			else
				local gate = gateByPart[hit.Instance :: BasePart]
				if gate then
					pendingGateLinks[key] = gate
				end
			end
		end
	end
	if next(pendingGateLinks) then
		for _, part in allGateParts do
			local p = part :: BasePart
			savedCollide[p] = p.CanCollide
			p.CanCollide = false
		end
		for key, gate in pendingGateLinks do
			local node = (key - 1) // 8 + 1
			local dir = (key - 1) % 8 + 1
			local other = neighbor(grid, node, dir) :: number
			local from = Nav.position(grid, node) + Vector3.new(0, KNEE, 0)
			local to = Nav.position(grid, other) + Vector3.new(0, KNEE, 0)
			if not workspace:Raycast(from, to - from, gateless) then
				grid.links[key] = gate
			end
		end
		for part, collide in savedCollide do
			part.CanCollide = collide
		end
	end
	-- Diagonals only where both straight neighbors are linked too (no corner cutting).
	for node = 1, cols * rows do
		for dir = 5, 8 do
			local key = (node - 1) * 8 + dir
			if grid.links[key] then
				local sideX = if DX[dir] > 0 then 1 else 2
				local sideZ = if DZ[dir] > 0 then 3 else 4
				if not grid.links[(node - 1) * 8 + sideX] or not grid.links[(node - 1) * 8 + sideZ] then
					grid.links[key] = nil
				end
			end
		end
	end
	return grid
end

-- Opens everything that only a gate was blocking.
function Nav.openGate(grid: Grid, gateId: string)
	for node, gate in grid.gateOf do
		if gate == gateId then
			grid.open[node] = true
			grid.gateOf[node] = nil
		end
	end
	for key, value in grid.links do
		if value == gateId then
			grid.links[key] = true
		end
	end
end

-- Dijkstra from every source node over open links. Fills grid.distance.
function Nav.flow(grid: Grid, sources: { number })
	local count = grid.cols * grid.rows
	local distance = grid.distance
	for i = 1, count do
		distance[i] = INF
	end
	-- Binary heap of nodes keyed by distance.
	local heap: { number } = {}
	local keys: { number } = {}
	local function push(node: number, d: number)
		table.insert(heap, node)
		table.insert(keys, d)
		local i = #heap
		while i > 1 do
			local parent = i // 2
			if keys[parent] <= keys[i] then
				break
			end
			heap[parent], heap[i] = heap[i], heap[parent]
			keys[parent], keys[i] = keys[i], keys[parent]
			i = parent
		end
	end
	local function pop(): (number, number)
		local node, d = heap[1], keys[1]
		local last = #heap
		heap[1], keys[1] = heap[last], keys[last]
		heap[last], keys[last] = nil :: any, nil :: any
		local i = 1
		local n = #heap
		while true do
			local l, r = i * 2, i * 2 + 1
			local smallest = i
			if l <= n and keys[l] < keys[smallest] then
				smallest = l
			end
			if r <= n and keys[r] < keys[smallest] then
				smallest = r
			end
			if smallest == i then
				break
			end
			heap[smallest], heap[i] = heap[i], heap[smallest]
			keys[smallest], keys[i] = keys[i], keys[smallest]
			i = smallest
		end
		return node, d
	end
	for _, source in sources do
		if grid.open[source] and distance[source] > 0 then
			distance[source] = 0
			push(source, 0)
		end
	end
	while #heap > 0 do
		local node, d = pop()
		if d > distance[node] then
			continue
		end
		local base = (node - 1) * 8
		for dir = 1, 8 do
			if grid.links[base + dir] == true then
				local other = neighbor(grid, node, dir)
				if other and grid.open[other] then
					local nd = d + COST[dir]
					if nd < distance[other] then
						distance[other] = nd
						push(other, nd)
					end
				end
			end
		end
	end
end

-- The best next node from `node` (the open neighbor with the lowest distance), or nil.
function Nav.downhill(grid: Grid, node: number): number?
	local best: number? = nil
	local bestDistance = grid.distance[node] or INF
	local base = (node - 1) * 8
	for dir = 1, 8 do
		if grid.links[base + dir] == true then
			local other = neighbor(grid, node, dir)
			if other and grid.open[other] and grid.distance[other] < bestDistance then
				best, bestDistance = other, grid.distance[other]
			end
		end
	end
	return best
end

return Nav
