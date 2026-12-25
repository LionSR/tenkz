-- tenkz2, light cones: everything that a place depends on, or that depends on it.
--
--   : region \past (3,4)..(4,4)        the gates and wires from which these can be reached
--   : region \future U                 those that U can reach
--
-- A wire belongs to a cone if it leads to one of its gates.  The line becomes one with  \on  and the
-- places that are found, so a cone is a remark like others.
local Read = require_tenkz 'read'
local Space = require_tenkz 'space'
local Cell = require_tenkz 'cell'
local Refer = require_tenkz 'refer'
local N = require_tenkz 'net'
Read.clause('past', 'future')

local function start(net, ranges)
  local first = {}
  for _, range in ipairs(ranges) do
    local boxes = {}
    for i, item in ipairs(range) do
      local t = Refer.target(net, item)
      boxes[i] = t.node and type(item) == 'string' and t.node or t.block or Space.box(t.site, t.site)
    end
    local box = Space.hull(boxes)
    for _, n in ipairs(net.nodes) do if Space.touches(n, box) then first[#first + 1] = n end end
  end
  return first
end

-- All that is reached through the legs that do not lead the other way: a control line joins gates of
-- the same time.
local function reached(net, first, way)
  local list, seen = {}, {}
  local function visit(n) if not seen[n] then seen[n], list[#list + 1] = true, n end end
  for _, n in ipairs(first) do visit(n) end
  local i = 1
  while list[i] do
    for _, l in ipairs(list[i].legs) do
      if l.to and way * net.time.sign * l.dir[net.time.axis] > -Space.EPS then visit(l.to.node) end
    end
    i = i + 1
  end
  return list
end

-- without the wires that lead nowhere but out of the picture
local function without_ends(net, list, first, way)
  local keep, out = {}, {}
  for _, n in ipairs(first) do keep[n] = true end
  local function leads_on(n)
    if keep[n] ~= nil or n.kind == 'tensor' then return keep[n] ~= false end
    keep[n] = false
    for _, l in ipairs(n.legs) do
      if way * net.time.sign * l.dir[net.time.axis] > Space.EPS and l.to and leads_on(l.to.node) then
        keep[n] = true
      end
    end
    return keep[n]
  end
  for _, n in ipairs(list) do if leads_on(n) then out[#out + 1] = n end end
  return out
end

N.hook('cross', function(net)
  for _, line in ipairs(net.lines) do if line.past or line.future then
    local first, way = start(net, line.past or line.future), line.past and -1 or 1
    line.area = {}
    for _, n in ipairs(without_ends(net, reached(net, first, way), first, way)) do
      line.area[#line.area + 1] = { n.lo, n.hi }
    end
    net.remarks[#net.remarks + 1] = Cell.read(net, line)
  end end
end)
