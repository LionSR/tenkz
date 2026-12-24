-- tenkz2, isotopy: what may be done to a picture with braids without changing its meaning.
--
--   A line that passes over another one and comes back can be pulled away.
--   A line that passes over some legs of a tensor can be pulled across it, and then passes over
--   all its other legs.  So does one that passes under, and a crossing is a tensor, too.
--
-- The first one is the second move of Reidemeister, and the second one for a crossing the third.
-- A loop in a single line, the first move, changes the framing and is not pulled away.
--
-- Both are rules { P, Q } as in  match , with  .isotopy .  They never make new crossings, so
-- that the search ends; the search from the other side of an equation makes up for that.
local Graph = require_tenkz 'meaning'
local Isotopy = {}

local function pull_apart()
  local P, Q = Graph.new(), Graph.new()
  local a, b = P:add_braid(), P:add_braid()
  P:join('!a', a .. '.1')
  P:join(a .. '.3', b .. '.1')
  P:join(b .. '.3', '!b')
  P:join('!x', a .. '.2')
  P:join(a .. '.4', b .. '.4')
  P:join(b .. '.2', '!y')
  Q:join('!a', '!b')
  Q:join('!x', '!y')
  return { P, Q, isotopy = true }
end

-- ---------------------------------------------------------------- a line around a tensor
-- The ports of a crossing at a leg that leaves the tensor: where the line comes in and goes on,
-- and the inner and the outer end of the leg.  The line runs against the clock or with it.
local PORTS = {
  over = { against = { '1', '3', '4', '2' }, with = { '1', '3', '2', '4' } },
  under = { against = { '2', '4', '1', '3' }, with = { '4', '2', '1', '3' } },
}

-- A tensor and a line from !in to !out which crosses some of its legs.  Of the ports, in the
-- order against the clock, these are  first, first + step, ...
local function line_around(kind, first, step, count, pass)
  local G, n, crossed = Graph.new(), #kind.around, {}
  local v, e = G:add(kind.label, kind.bar, kind.ports, kind.braid), '!in'
  local come, go, inner, outer = table.unpack(PORTS[pass][step > 0 and 'against' or 'with'])
  for i = 0, count - 1 do
    local p, c = kind.around[(first + i * step - 1) % n + 1], G:add_braid()
    crossed[p] = true
    G:join(e, c .. '.' .. come)
    G:join(v .. '.' .. p, c .. '.' .. inner)
    G:join(c .. '.' .. outer, '!' .. p)
    e = c .. '.' .. go
  end
  G:join(e, '!out')
  for _, p in ipairs(kind.around) do if not crossed[p] then G:join(v .. '.' .. p, '!' .. p) end end
  return G
end

local function pull_across(rules, kind)
  local n = #kind.around
  for count = (n + 1) // 2, n do for first = 1, n do for pass in pairs(PORTS) do
    rules[#rules + 1] = {
      line_around(kind, first, 1, count, pass),
      line_around(kind, first - 1, -1, n - count, pass), isotopy = true }
  end end end
end

-- ---------------------------------------------------------------- the tensors of some graphs
-- The ports of tensor v against the clock, as it is drawn; nothing if one of its legs leaves
-- the plane.
local function around(G, v)
  if G.braid[v] then return G.ports[v] end
  local list, V = {}, G.node[v].V
  for i, p in ipairs(G.ports[v]) do
    local l = G.leg[v .. '.' .. p]
    local d = l.heading or { l.dir[1], l.dir[V] }
    local x, y = d[1], d[2]
    if x == 0 and y == 0 or not l.heading and l.dir[5 - V] ~= 0 then return nil end
    -- along a side the legs go on against the clock, too
    list[i] = { p, math.atan(y, x), (l.at or 0) * (l.across == V and x or -y) }
  end
  table.sort(list, function(a, b)
    if a[2] ~= b[2] then return a[2] < b[2] end
    return a[3] < b[3]
  end)
  for i, p in ipairs(list) do list[i] = p[1] end
  return list
end

-- the same for all ways to begin
local function cycle(list)
  local best
  for i = 1, #list do
    local s = table.concat(list, ' ', i) .. ' ' .. table.concat(list, ' ', 1, i - 1)
    if not best or s < best then best = s end
  end
  return best or ''
end

-- The kinds of tensors in some graphs.  One that is drawn in two ways that differ by more than
-- a turn has no order of its ports.
local function kinds_of(graphs)
  local kinds, order = {}, {}
  for _, G in ipairs(graphs) do for v = 1, G.n do
    local key = G:tensor(v) .. ' ' .. table.concat(G.ports[v], ' ')
    local list = around(G, v)
    if not kinds[key] then
      kinds[key] = { label = G.label[v], bar = G.bar[v], ports = G.ports[v], braid = G.braid[v],
                     around = list }
      order[#order + 1] = kinds[key]
    elseif not list or kinds[key].around and cycle(list) ~= cycle(kinds[key].around) then
      kinds[key].around = nil
    end
  end end
  return order
end

-- The rules for the tensors in a list of graphs that were read from pictures; none if there are
-- no crossings.
function Isotopy.rules(graphs)
  local any = false
  for _, G in ipairs(graphs) do any = any or G:has_braids() end
  if not any then return {} end
  local rules = { pull_apart() }
  for _, kind in ipairs(kinds_of(graphs)) do
    if kind.around then pull_across(rules, kind) end
  end
  return rules
end

return Isotopy
