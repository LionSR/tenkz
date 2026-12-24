-- tenkz2, circuits: a control finds its gate.  The gates are declared in tenkz2-circuit.tex.
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local N = require_tenkz 'net'
W.word('controls', 'target', 'link', 'bit', 'noise')

-- ---------------------------------------------------------------- control lines
-- A control joins the nearest gate of its time, a target first, else the one on the wires after
-- it; two controls or two swaps with nothing else at this time join each other.  link=2 names the
-- tensor two wires on, link=none none.  Time may run any way, see time.
local function gate_at(net, t, s)                  -- at the time t on the wire s
  local a, b = net.time.axis, net.time.across
  for _, n in ipairs(net.nodes) do
    local here = n.lo[a] <= t and t <= n.hi[a] and n.lo[b] <= s and s <= n.hi[b]
    if here and (n.type or n.kind == 'wire') then return n end
  end
end

-- a state between the two ends of a control line stands on paper of its own, over the line
local function lift(net, n, m)
  local a, b = net.time.axis, net.time.across
  for s = math.min(n.hi[b], m.hi[b]) + 1, math.max(n.lo[b], m.lo[b]) - 1 do
    local g = gate_at(net, n.lo[a], s)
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
  local b, d = net.time.across, { 0, 0, 0 }
  lift(net, n, m)
  if m.lo[b] < n.lo[b] then n, m = m, n end
  d[b] = 1
  Space.join(leg_for(n, d, n.hi), leg_for(m, Space.neg(d), m.lo))
end

-- the first gate on the wires in one direction, and the first control of the same kind
local function look(net, n, step)
  local a, b, twin = net.time.axis, net.time.across, nil
  for s = n.lo[b] + step, net.span[step], step do
    local m = gate_at(net, n.lo[a], s)
    if m and m.type then
      if m.look.controls == n.look.controls then twin = twin or m
      elseif m.look.controls then return nil, twin
      elseif #m.type.ports > 1 then return m, twin end       -- else a vector, which it passes
    end
  end
  return nil, twin
end

local function gate_of(net, n)
  local after, twin = look(net, n, net.time.next)
  if n.look.controls == 'equal' then return twin end
  local before = look(net, n, -net.time.next)
  if after and before then return before.look.target and not after.look.target and before or after end
  return after or before or twin
end

N.hook('join', function(net)
  if #net.nodes == 0 then return end
  local all, a, b = Space.hull(net.nodes), net.time.axis, net.time.across
  net.span = { [-1] = all.lo[b], [1] = all.hi[b] }
  for _, n in ipairs(net.nodes) do
    local link, controls = n.look.link, n.look.controls
    n.look.note = n.look.note or n.look.bit or n.look.noise    -- what it writes, and how often it errs
    if tonumber(link or '') then
      local m = gate_at(net, n.lo[a], n.lo[b] + net.time.next * tonumber(link))
      draw_line(net, n, m or S.fail('link=%s leads to no gate', link))
    elseif controls and controls ~= 'none' and link ~= 'none' then
      local m = gate_of(net, n)
      if m then draw_line(net, n, m) end
    end
  end
end)
