-- tenkz2, empty cells: with  empty=wire  the wires of a picture run on through what says nothing.
--
-- They run along the time of the picture: from a tensor with a leg out, or toward the first one if
-- that has a leg in.  A vector between other cells begins a wire if it is a ket and ends one if
-- it is a bra.  The places are those of the box around all tensors; a row of a coarser lattice
-- has the places of that lattice.
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Ports = require_tenkz 'ports'
local Empty = {}

-- the tensors on whole sites; others stand between the places
local function on_sites(net)
  local out = {}
  for _, n in ipairs(net.nodes) do
    if Space.is_whole(n.lo) and Space.is_whole(n.hi) then out[#out + 1] = n end
  end
  return out
end

-- the first tensor behind the place p up the axis a (step 1) or down (step -1)
local function next_to(p, nodes, a, step)
  local best, near
  for _, n in ipairs(nodes) do
    local d = step > 0 and n.lo[a] - p.hi[a] or p.lo[a] - n.hi[a]
    if d > Space.EPS and (not near or d < near) then
      local line = Space.box(p.lo, p.hi)
      line.lo[a], line.hi[a] = n.lo[a], n.hi[a]
      if Space.touches(n, line) then best, near = n, d end
    end
  end
  return best
end

-- can the tensor n have a leg to this side, `in' or `out', on the line of the place p?
local function reaches(net, n, side, p, box)
  local a, foot = net.time.axis, Space.middle(p)
  if S.is_vector(n.text) then
    local outermost = n.lo[a] == box.lo[a] or n.hi[a] == box.hi[a]
    return outermost or (n.text:find '\\rangle' and 'out' or 'in') == side
  end
  local up = (side == 'out') == (net.time.sign > 0)
  foot[a] = up and n.hi[a] or n.lo[a]
  return Ports.may_reach(n, net.time:word(side), foot)
end

local function is_on_a_wire(net, nodes, p, box)
  local a, sign = net.time.axis, net.time.sign
  local before, after = next_to(p, nodes, a, -sign), next_to(p, nodes, a, sign)
  if before then return reaches(net, before, 'out', p, box) end
  return not after or reaches(net, after, 'in', p, box)
end

-- The cells for the wires;  matrix  is the box of the rows and columns that were written.
function Empty.cells(net, matrix)
  local nodes, V, out, grains = on_sites(net), net.V, {}, {}
  local boxes = table.move(nodes, 1, #nodes, 2, { matrix or nodes[1] })
  if #boxes == 0 then return out end
  local box = Space.hull(boxes)
  for _, n in ipairs(nodes) do for v = n.lo[V], n.hi[V] do
    if not grains[v] or n.grain[1] > grains[v][1] then grains[v] = n.grain end
  end end
  for v = box.lo[V], box.hi[V] do
    local grain = grains[v] or Space.SITE
    for x = box.lo[1], box.hi[1], grain[1] do
      local site = { (x - 1) // grain[1] + 1, (v - 1) // grain[2] + 1, grain = grain }
      local p, taken = Space.block(site, V), false
      for _, n in ipairs(nodes) do taken = taken or Space.touches(n, p) end
      if p.lo[V] == v and not taken and is_on_a_wire(net, nodes, p, box) then
        local cell = { text = net.time.wire, mods = {}, grain = grain, site = site }
        if matrix and Space.touches(matrix, p) then
          cell.site, cell.row, cell.col = nil, matrix.hi[V] + 1 - p.hi[V], p.lo[1]
        end
        out[#out + 1] = cell
      end
    end
  end
  return out
end

return Empty
