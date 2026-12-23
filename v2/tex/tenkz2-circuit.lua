-- tenkz2, circuits: a control finds its gate.  The gates are declared in tenkz2-circuit.tex.
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local N = require_tenkz 'net'
W.word('controls', 'target', 'link')

-- ---------------------------------------------------------------- control lines
-- A control joins the nearest gate of its column, a target first, else the one below it;
-- two controls or two swaps with nothing else in the column join each other.  link=2 names
-- the tensor two rows below, link=none none.
local function controls(net)
  local V = net.V
  local function at(x, v)
    for _, m in ipairs(net.nodes) do if m.lo[1] <= x and x <= m.hi[1] and m.lo[V] <= v and v <= m.hi[V] and (m.type or m.kind == 'wire') then return m end end
  end
  local low, high = math.huge, -math.huge
  for _, n in ipairs(net.nodes) do low, high = math.min(low, n.lo[V]), math.max(high, n.hi[V]) end
  local function line(n, m)
    local d = { 0, 0, 0 }; d[V] = m.lo[V] < n.lo[V] and -1 or 1
    local a, b = N.leg(n, 'link', 1, d, n.lo), N.leg(m, 'link', 1, N.neg(d), m.hi)
    n.links = (n.links or 0) + 1; m.links = (m.links or 0) + 1
    a.index, b.index = n.links, m.links; a.link, b.link = true, true
    n.legs[#n.legs + 1] = a; m.legs[#m.legs + 1] = b; N.join(a, b)
  end
  local function first(n, step)            -- the first gate and the first equal on this side
    local equal
    for v = n.lo[V] + step, step < 0 and low or high, step do
      local m = at(n.lo[1], v)
      if m and m.type then
        if m.look.controls == n.look.controls then equal = equal or m
        elseif not m.look.controls and #m.type.ports > 1 then return m, equal
        else return nil, equal end
      end
    end
    return nil, equal
  end
  for _, n in ipairs(net.nodes) do
    local link = tonumber(n.look.link or '')
    if link then line(n, at(n.lo[1], n.lo[V] - link) or S.fail('link=%d leads to no gate', link))
    elseif n.look.controls and n.look.controls ~= 'none' and n.look.link ~= 'none' then
      local below, twin = first(n, -1)
      local above = first(n, 1)
      if n.look.controls == 'equal' then if twin then line(n, twin) end
      elseif below or above then line(n, (not below or above and above.look.target and not below.look.target) and above or below)
      elseif twin then line(n, twin) end
    end
  end
end

N.hook('join', controls)
