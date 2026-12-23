-- tenkz2, circuits: a control finds its gate.  The gates are declared in tenkz2-circuit.tex.
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local N = require_tenkz 'net'
W.word('controls', 'target', 'link')

-- ---------------------------------------------------------------- control lines
-- A control joins the nearest gate of its column, a target first, else the one below it;
-- two controls or two swaps with nothing else in the column join each other.  link=2 names
-- the tensor two rows below, link=none none.
local function gate_at(net, x, v)
  local V = net.V
  for _, n in ipairs(net.nodes) do
    local here = n.lo[1] <= x and x <= n.hi[1] and n.lo[V] <= v and v <= n.hi[V]
    if here and (n.type or n.kind == 'wire') then return n end
  end
end

-- a state between the two ends of a control line stands on paper of its own, over the line
local function lift(net, n, m)
  local V = net.V
  for v = math.min(n.hi[V], m.hi[V]) + 1, math.max(n.lo[V], m.lo[V]) - 1 do
    local g = gate_at(net, n.lo[1], v)
    if g and g.type and S.is_vector(g.text) then g.sty.label = W.chain('fill=paper', g.sty.label) end
  end
end

-- the leg of n at which a line in direction d begins: that of a bent wire, or a new one
local function leg_for(n, d, site)
  for _, l in ipairs(n.kind == 'wire' and n.legs or {}) do
    if not l.to and Space.same(l.dir, d) then return l end
  end
  n.links = (n.links or 0) + 1
  local l = Space.leg(n, 'link', n.links, d, site)
  l.link, n.legs[#n.legs + 1] = true, l
  return l
end

local function draw_line(net, n, m)
  lift(net, n, m)
  local d = { 0, 0, 0 }
  d[net.V] = m.lo[net.V] < n.lo[net.V] and -1 or 1
  Space.join(leg_for(n, d, n.lo), leg_for(m, Space.neg(d), m.hi))
end

-- the first gate above (step 1) or below (step -1), and the first control of the same kind
local function look(net, n, step)
  local V, twin = net.V, nil
  local last = net.span[step]
  for v = n.lo[V] + step, last, step do
    local m = gate_at(net, n.lo[1], v)
    if m and m.type then
      if m.look.controls == n.look.controls then twin = twin or m
      elseif m.look.controls then return nil, twin
      elseif #m.type.ports > 1 then return m, twin end       -- else a vector, which it passes
    end
  end
  return nil, twin
end

local function gate_of(net, n)
  local below, twin = look(net, n, -1)
  if n.look.controls == 'equal' then return twin end
  local above = look(net, n, 1)
  if below and above then return above.look.target and not below.look.target and above or below end
  return below or above or twin
end

N.hook('join', function(net)
  if #net.nodes == 0 then return end
  local all, V = Space.hull(net.nodes), net.V
  net.span = { [-1] = all.lo[V], [1] = all.hi[V] }
  for _, n in ipairs(net.nodes) do
    local link, controls = n.look.link, n.look.controls
    if tonumber(link or '') then
      local m = gate_at(net, n.lo[1], n.lo[V] - tonumber(link))
      draw_line(net, n, m or S.fail('link=%s leads to no gate', link))
    elseif controls and controls ~= 'none' and link ~= 'none' then
      local m = gate_of(net, n)
      if m then draw_line(net, n, m) end
    end
  end
end)
