-- tenkz2, meaning: what a picture denotes.  Tensors with named ports, wires, and numbered ends
-- on the outside; lengths and places play no part.
--
--   end    a string:   3.left   the port left of tensor 3
--                      !up.2    the second open end on the side up
--                      !@x      the open end with the label x                 (see by_name)
--   graph  .n .loops           the number of tensors, and of circles of bare wire
--          .label[v] .bar[v]   the label of tensor v as nested lists, and is it the complex
--                              conjugate of the tensor with this label?
--          .ports[v]           its ports in order
--          .braid[v]           is it a crossing of two wires?  Its ports are 1 2 3 4 against the
--                              clock; the wire from 1 to 3 is above.  After half a turn it is
--                              the same, so 1 and 3, 2 and 4 are only names (see  Graph.half )
--          .mate[e]            the other end of the wire
--          .name[e]            what is written at an open end
--          .node[v] .leg[e]    where they are in the network, if it was read from one
--          .code .order        what  key  has found: the canonical name, and the tensors in its order
local S = require_tenkz 'syntax'
local Graph = {}
Graph.__index = Graph

-- ---------------------------------------------------------------- ends
function Graph.is_open(e) return e:sub(1, 1) == '!' end

-- the tensor and the port of an end that is not open
function Graph.split(e)
  local v, port = e:match('^(%d+)%.(.*)$')
  return tonumber(v), port
end

-- the direction of an end:  left  for  3.left2  and for  !left.2
function Graph.side(e) return e:match('^!(%a+)') or e:match('^%d+%.(%a+)') end
local is_open, split = Graph.is_open, Graph.split

local SORT = { up = 'site', down = 'site', left = 'bond', right = 'bond', back = 'bond', front = 'bond' }
-- An end up or down is physical, a  'site' , and any other side is virtual, a  'bond' .  Nothing for an end
-- that is known by its label, which may be either.
function Graph.sort(e) return SORT[Graph.side(e) or ''] end

-- ---------------------------------------------------------------- building a graph
function Graph.new()
  return setmetatable({ n = 0, loops = 0, label = {}, bar = {}, ports = {}, braid = {}, mate = {},
                        name = {}, node = {}, leg = {} }, Graph)
end

-- a new tensor; returns its number
function Graph:add(label, bar, ports, braid)
  self.n = self.n + 1
  self.label[self.n], self.ports[self.n], self.braid[self.n] = label, ports, braid
  self.bar[self.n] = bar and not S.is_sign(label)
  return self.n
end

-- contract two ends
function Graph:join(a, b) self.mate[a], self.mate[b] = b, a end

-- ---------------------------------------------------------------- crossings
local HALF = { ['1'] = '3', ['2'] = '4', ['3'] = '1', ['4'] = '2' }
-- a new crossing; returns its number
function Graph:add_braid() return self:add({ '\\braid' }, false, { '1', '2', '3', '4' }, true) end
-- has it any?
function Graph:has_braids() return next(self.braid) ~= nil end

-- the port of a crossing after half a turn, if it is turned
function Graph.half(port, turned) return turned and HALF[port] or port end
local half = Graph.half

-- ---------------------------------------------------------------- changing all tensors
-- the same graph with other tensors:  change(label, bar)  is the new label and its bar
function Graph:relabel(change)
  local H = Graph.new()
  for _, field in ipairs { 'loops', 'mate', 'name', 'node', 'leg' } do H[field] = self[field] end
  for v = 1, self.n do
    local label, bar = change(self.label[v], self.bar[v])
    H:add(label, bar, self.ports[v], self.braid[v])
  end
  return H
end

-- the complex conjugate; that of an equation is again an equation
function Graph:conjugate()
  return self:relabel(function(label, bar) return label, not bar end)
end

-- ---------------------------------------------------------------- reading a graph
-- equal tensors have equal names
function Graph:tensor(v) return (self.bar[v] and '\\bar' or '') .. S.key(self.label[v]) end

-- the open ends in order
function Graph:open_ends()
  local out = {}
  for e in pairs(self.mate) do if is_open(e) then out[#out + 1] = e end end
  table.sort(out)
  return out
end

-- the same as one text, equal for graphs that can stand for each other
function Graph:outside() return table.concat(self:open_ends(), ' ') end

-- every wire once, as { a, b } with a < b, in the order of a
function Graph:wires()
  local out = {}
  for a, b in pairs(self.mate) do if a < b then out[#out + 1] = { a, b } end end
  table.sort(out, function(p, q) return p[1] < q[1] end)
  return out
end

-- the connected parts as lists of tensors;  along(end)  says which wires count, without it all
function Graph:parts(along)
  local seen, out = {}, {}
  for first = 1, self.n do if not seen[first] then
    local part, stack = {}, { first }
    seen[first] = true
    while #stack > 0 do
      local v = table.remove(stack)
      part[#part + 1] = v
      for _, p in ipairs(self.ports[v]) do
        local far = (not along or along(v .. '.' .. p)) and self.mate[v .. '.' .. p]
        local w = far and not is_open(far) and split(far)
        if w and not seen[w] then
          seen[w] = true
          stack[#stack + 1] = w
        end
      end
    end
    out[#out + 1] = part
  end end
  return out
end

-- the same graph with its open ends known by their labels instead of their places; nothing
-- unless every open end has a label of its own
function Graph:by_name()
  local new, seen = {}, {}
  for _, e in ipairs(self:open_ends()) do
    local label = self.name[e]
    local x = label and S.key(S.label(label))
    if not x or seen[x] then return nil end
    new[e], seen[x] = '!@' .. x, true
  end
  local H = Graph.new()
  for field, x in pairs(self) do H[field] = x end
  H.leg, H.mate, H.name = {}, {}, {}
  for e, l in pairs(self.leg) do H.leg[new[e] or e] = l end
  for a, b in pairs(self.mate) do H.mate[new[a] or a] = new[b] or b end
  return H
end

-- ---------------------------------------------------------------- canonical names
-- Ports have names, so a connected part is rigid: number one tensor, and walking along the
-- wires numbers all others.  Equal graphs give equal descriptions in these numbers.
--
--   numbering  .count .of[v]   how many tensors have a number, and the number of tensor v
--              .turned[v]      is it a crossing that is read after half a turn?
local function new_numbering() return { count = 0, of = {}, turned = {} } end
local function give_number(numbering, v, turned)
  numbering.count = numbering.count + 1
  numbering.of[v], numbering.turned[v] = numbering.count, turned
end

-- a crossing is read so that the port at which it is reached first is 1 or 2
local function must_turn(G, v, port) return G.braid[v] and (port == '3' or port == '4') end

-- Number everything that hangs together with a tensor, and describe it.
local function describe(G, keys, first, turned, numbering)
  local queue, rows = { first }, {}
  give_number(numbering, first, turned)
  while #rows < #queue do
    local v = queue[#rows + 1]
    local row = { keys[v] }
    for _, p in ipairs(G.ports[v]) do
      local far = G.mate[v .. '.' .. half(p, numbering.turned[v])]
      if is_open(far) then row[#row + 1] = p .. far
      else
        local w, q = split(far)
        if not numbering.of[w] then
          give_number(numbering, w, must_turn(G, w, q))
          queue[#queue + 1] = w
        end
        row[#row + 1] = p .. '>' .. numbering.of[w] .. '.' .. half(q, numbering.turned[w])
      end
    end
    rows[#rows + 1] = table.concat(row, ' ')
  end
  return table.concat(rows, ';')
end

-- what hangs together with the open ends is numbered from these ends
local function describe_open(G, keys, numbering)
  local code = {}
  for i, e in ipairs(G:open_ends()) do
    local far = G.mate[e]
    if is_open(far) then code[i] = e .. '=' .. far
    else
      local v, p = split(far)
      if numbering.of[v] then code[i] = e .. '>' .. numbering.of[v] .. '.' .. half(p, numbering.turned[v])
      else
        local turned = must_turn(G, v, p)
        code[i] = e .. '>.' .. half(p, turned) .. '[' .. describe(G, keys, v, turned, numbering) .. ']'
      end
    end
  end
  return table.concat(code, '\n')
end

-- A part without open ends is numbered from the tensor that gives the least description.
local function describe_closed(G, keys, part)
  local best
  table.sort(part)
  local function try(v, turned)
    local numbering = new_numbering()
    local code = describe(G, keys, v, turned, numbering)
    if not best or code < best.code then best = { code = code, of = numbering.of, first = part[1] } end
  end
  for _, v in ipairs(part) do
    try(v, false)
    if G.braid[v] then try(v, true) end
  end
  return best
end

local function describe_all_closed(G, keys, numbering)
  local out = {}
  if numbering.count == G.n then return out end
  for _, part in ipairs(G:parts()) do
    if not numbering.of[part[1]] then out[#out + 1] = describe_closed(G, keys, part) end
  end
  table.sort(out, function(p, q)                   -- equal parts in any order, as long as it is one
    if p.code ~= q.code then return p.code < q.code end
    return p.first > q.first
  end)
  return out
end

-- the canonical name: two graphs are equal if and only if their keys are
function Graph:key()
  if self.code then return self.code end
  local keys, numbering = {}, new_numbering()
  for v = 1, self.n do keys[v] = self:tensor(v) end
  local open = describe_open(self, keys, numbering)
  local closed, codes = describe_all_closed(self, keys, numbering), {}
  self.order = {}
  for v, i in pairs(numbering.of) do self.order[i] = v end
  for k, part in ipairs(closed) do
    local before = #self.order
    for v, i in pairs(part.of) do self.order[before + i] = v end
    codes[k] = part.code
  end
  self.code = open .. '\n' .. table.concat(codes, '\n') .. '\n' .. self.loops
  return self.code
end

-- the tensor of an equal graph that each tensor of this one is
function Graph:partners(H)
  if self:key() ~= H:key() then S.fail 'these graphs are not equal' end
  local out = {}
  for i, v in ipairs(self.order) do out[v] = H.order[i] end
  return out
end

-- ---------------------------------------------------------------- from a network
--   reader  .graph         what has been read so far
--           .number[n]     the number of a tensor n of the network
--           .turned[n]     is it read with its two ends exchanged?
--           .pair[l]       the wire in a wire cell that begins with a leg
--           .crossing[c]   the number of a crossing of the network
local Reader = {}
Reader.__index = Reader

-- V^\dagger is the conjugate of V with its two ends exchanged.  That has a meaning only for
-- tensors with one kind of input and output; otherwise the dagger is a part of the name.
local function read_label(n)
  local label, bar = S.bar(n.label)
  local base, turned, conjugate = S.transposed(label)
  if turned then
    local seen = {}
    for _, l in ipairs(n.legs) do seen[l.port] = true end
    local flat, tall = seen.left or seen.right or seen.out or seen['in'], seen.up or seen.down
    if not flat == not tall then return label, bar, false end
  end
  return base, bar ~= conjugate, turned
end

local OTHER = { left = 'right', right = 'left', up = 'down', down = 'up', out = 'in', ['in'] = 'out' }
function Reader:port(l)
  local word = self.turned[l.node] and OTHER[l.port] or l.port
  return word .. (l.index > 1 and l.index or '')
end

-- the leg at the other end of the wire in a cell
function Reader:through(l)
  local pair = self.pair[l]
  return pair and pair[pair[1] == l and 2 or 1]
end

-- Is this leg a port of its tensor?  A hidden leg means that there is no wire, whatever lies
-- in between.
function Reader:is_port(l)
  while l.to do
    l = self:through(l.to)
    if not l then return true end
  end
  return not l.hidden
end

-- a tensor without legs and without a name says nothing: a place kept free, a point that marks one
local function is_nothing(n) return n.kind == 'tensor' and #n.legs == 0 and n.text == '' end

function Reader:read_tensors(net)
  for _, n in ipairs(net.nodes) do
    if n.dots then S.fail('the dots do not repeat a column') end
    if n.kind == 'tensor' and not is_nothing(n) then
      local label, bar, turned = read_label(n)
      local ports = {}
      self.turned[n] = turned
      for _, l in ipairs(n.legs) do
        if self:is_port(l) then ports[#ports + 1] = self:port(l) end
      end
      table.sort(ports)
      local v = self.graph:add(label, bar, ports)
      self.number[n], self.graph.node[v] = v, n
    end
  end
end

function Reader:tensor_end(l)
  local e = self.number[l.node] .. '.' .. self:port(l)
  self.graph.leg[e] = l
  return e
end

function Reader:open_end(l)
  local e = '!' .. l.side .. '.' .. l.number
  self.graph.name[e], self.graph.leg[e] = l.label, l
  return e
end

-- ---------------------------------------------------------------- walking along a wire
-- Add the ends at the crossings on a piece of wire, in the order in which they are passed.
function Reader:pass(ends, piece, forward)
  local met = piece and piece.met or {}
  for i = 1, #met do
    local e = met[forward and i or #met + 1 - i]
    local v = self.crossing[e.crossing]
    local first = e.above or e.crossing.sign > 0
    local a, b = v .. (e.above and '.1' or '.2'), v .. (e.above and '.3' or '.4')
    if first ~= forward then a, b = b, a end
    ends[#ends + 1] = a
    ends[#ends + 1] = b
  end
end

-- Go from the leg l along its wire, through all wire cells.  Returns the end it leads to, if
-- it does not come back to l, and all ends at crossings on the way.
function Reader:walk(l)
  local ends, first = {}, l
  repeat
    self:pass(ends, l.piece, l.piece and l.piece.from == l)
    if not l.to then return not l.hidden and self:open_end(l) or nil, ends end
    l = l.to
    if self.number[l.node] then return self:tensor_end(l), ends end
    if not self.pair[l] then S.fail('a line ends on a wire where there is no gate') end
    self:pass(ends, self.pair[l].piece, self.pair[l][1] == l)
    l = self:through(l)
  until l == first
  return nil, ends
end

-- Join an end to the first crossing on the way from a leg, and so on to the far end.
function Reader:join_along(e, l, before)
  local far, ends = self:walk(l)
  ends = table.move(ends, 1, #ends, #before + 1, before)
  if not far then
    if #ends > 0 then S.fail('a wire that leads to nothing crosses another one') end
    return
  end
  for i = 1, #ends, 2 do
    self.graph:join(e, ends[i])
    e = ends[i + 1]
  end
  self.graph:join(e, far)
end

function Reader:read_wires(net)
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if self.number[n] then
      if self:is_port(l) then self:join_along(self:tensor_end(l), l, {}) end
    elseif not l.to and self.pair[l] and not l.hidden then        -- from an open end into a cell
      local ends = {}
      self:pass(ends, l.piece, false)
      self:pass(ends, self.pair[l].piece, self.pair[l][1] == l)
      self:join_along(self:open_end(l), self:through(l), ends)
    end
  end end
end

-- Wires that come back to where they begin.  Without a crossing they are circles.
function Reader:read_circles(net)
  local done = {}
  local function mark(l)                           -- false if the wire has an end
    local x = l
    repeat
      done[x] = true
      if not x.to or self.number[x.to.node] then return false end
      done[x.to] = true
      x = self:through(x.to)
    until x == l
    return true
  end
  for _, n in ipairs(net.nodes) do for _, p in ipairs(n.pairs or {}) do
    if not done[p[1]] and mark(p[1]) then
      local _, ends = self:walk(p[1])
      if #ends == 0 then self.graph.loops = self.graph.loops + 1 end
      for i = 2, #ends, 2 do self.graph:join(ends[i], ends[i % #ends + 1]) end
    end
  end end
end

-- the graph of a network
function Graph.of(net)
  local graph = Graph.new()
  local reader = setmetatable({ graph = graph, number = {}, turned = {}, pair = {}, crossing = {} }, Reader)
  for _, n in ipairs(net.nodes) do for _, p in ipairs(n.pairs or {}) do
    reader.pair[p[1]], reader.pair[p[2]] = p, p
  end end
  if net.veiled then S.fail('a line passes over or under the tensor %s , not beside it', net.veiled.text) end
  reader:read_tensors(net)
  for _, c in ipairs(net.crossings) do
    reader.crossing[c] = graph:add_braid()
    graph.node[graph.n] = c
  end
  reader:read_wires(net)
  reader:read_circles(net)
  return graph
end

return Graph
