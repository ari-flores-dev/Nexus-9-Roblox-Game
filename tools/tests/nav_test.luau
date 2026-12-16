-- Last Bastion nav self-check (pure Luau, no Roblox): from the repo root run
--   luau tools/tests/nav_test.luau
-- It loads Nav with a stub Vector3 (only the pure parts run here), closes a gate between two halves of a tiny grid and
-- checks the flow field only connects them once the gate opens.
Vector3 = { new = function(x, y, z) return { X = x, Y = y, Z = z } end }
local Nav = require("../../src/server/Modes/Bastion/Nav")
-- 5x5 grid, a wall at col 3 except a gate at row 5
local cols, rows = 5, 5
local grid = { min = { X = 0, Y = 0 }, spacing = 4, cols = cols, rows = rows, ground = {}, open = {}, gateOf = {}, links = {}, distance = {} }
for n = 1, 25 do grid.ground[n] = 0; grid.open[n] = true end
for r = 1, 5 do
  local n = Nav.index(grid, 3, r)
  grid.open[n] = false
  if r == 5 then grid.gateOf[n] = "A" end
end
for n = 1, 25 do
  for dir = 1, 8 do
    local o = Nav.neighbor(grid, n, dir)
    if o then
      if grid.open[n] and grid.open[o] then grid.links[(n-1)*8+dir] = true
      elseif (grid.open[n] or grid.gateOf[n]) and (grid.open[o] or grid.gateOf[o]) then grid.links[(n-1)*8+dir] = grid.gateOf[n] or grid.gateOf[o] end
    end
  end
end
local src = Nav.index(grid, 5, 1)
Nav.flow(grid, { src })
local start = Nav.index(grid, 1, 1)
assert(grid.distance[start] == math.huge, "closed gate should block")
Nav.openGate(grid, "A")
Nav.flow(grid, { src })
assert(grid.distance[start] < math.huge, "open gate should connect")
-- walk downhill to the source
local node, steps = start, 0
while node ~= src do
  node = assert(Nav.downhill(grid, node)); steps += 1
  assert(steps < 30)
end
print("ok", grid.distance[start], steps)
