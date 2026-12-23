-- tenkz2, graphs: what a picture denotes.  Tensors with named ports, wires, and numbered ends
-- on the outside; lengths and places play no part.
--
--   end    a string:   3.left   the port left of tensor 3
--                      !up.2    the second open end on the side up
--                      !@x      the open end with the label x                 (see by_name)
--   graph  .n .loops           the number of tensors, and of circles of bare wire
--          .label[v] .bar[v]   the label of tensor v as nested lists, and is it the complex
--                              conjugate of the tensor with this label?
--          .ports[v]           its ports in order
--          .mate[e]            the other end of the wire
--          .name[e]            what is written at an open end
--          .node[v] .leg[e]    where they are in the network, if it was read from one
--          .code .order        after key(): the canonical name, and the tensors in its order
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

-- ---------------------------------------------------------------- building a graph
function Graph.new()
  local new = { n = 0, loops = 0 }
  for _, field in ipairs { 'label', 'bar', 'ports', 'mate', 'name', 'node', 'leg' } do new[field] = {} end
  return setmetatable(new, Graph)
end

function Graph:add(label, bar, ports)
  self.n = self.n + 1
  self.label[self.n], self.ports[self.n] = label, ports
  self.bar[self.n] = bar and not S.is_real(label)
  return self.n
end

function Graph:join(a, b) self.mate[a], self.mate[b] = b, a end

-- the same graph with other tensors:  change(label, bar)  is the new label and its bar
function Graph:relabel(change)
  local H = Graph.new()
  H.loops, H.mate, H.name = self.loops, self.mate, self.name
  for v = 1, self.n do
    local label, bar = change(self.label[v], self.bar[v])
    H:add(label, bar, self.ports[v])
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

function Graph:open_ends()
  local out = {}
  for e in pairs(self.mate) do if is_open(e) then out[#out + 1] = e end end
  table.sort(out)
  return out
end

function Graph:outside() return table.concat(self:open_ends(), ' ') end

-- every wire once, as { a, b } with a < b, in the order of a
function Graph:wires()
  local out = {}
  for a, b in pairs(self.mate) do if a < b then out[#out + 1] = { a, b } end end
  table.sort(out, function(p, q) return p[1] < q[1] end)
  return out
end

-- the connected parts as lists of tensors
function Graph:parts()
  local seen, out = {}, {}
  for first = 1, self.n do if not seen[first] then
    local part, stack = {}, { first }
    seen[first] = true
    while #stack > 0 do
      local v = table.remove(stack)
      part[#part + 1] = v
      for _, p in ipairs(self.ports[v]) do
        local far = self.mate[v .. '.' .. p]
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
  H.n, H.loops, H.label, H.bar, H.ports = self.n, self.loops, self.label, self.bar, self.ports
  H.node = self.node
  for e, l in pairs(self.leg) do H.leg[new[e] or e] = l end
  for a, b in pairs(self.mate) do H.mate[new[a] or a] = new[b] or b end
  return H
end

-- ---------------------------------------------------------------- canonical names
-- Ports have names, so a connected part is rigid: number one tensor, and walking along the
-- wires numbers all others.  Equal graphs give equal descriptions in these numbers.
--
--   numbering  .count .of[v]   how many tensors have a number, and the number of tensor v
local function give_number(numbering, v)
  numbering.count = numbering.count + 1
  numbering.of[v] = numbering.count
end

-- number everything that hangs together with a tensor, and describe it
local function describe(G, keys, first, numbering)
  local queue, rows = { first }, {}
  give_number(numbering, first)
  while #rows < #queue do
    local v = queue[#rows + 1]
    local row = { keys[v] }
    for _, p in ipairs(G.ports[v]) do
      local far = G.mate[v .. '.' .. p]
      if is_open(far) then row[#row + 1] = p .. far
      else
        local w, q = split(far)
        if not numbering.of[w] then
          give_number(numbering, w)
          queue[#queue + 1] = w
        end
        row[#row + 1] = p .. '>' .. numbering.of[w] .. '.' .. q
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
      if numbering.of[v] then code[i] = e .. '>' .. numbering.of[v] .. '.' .. p
      else code[i] = e .. '>.' .. p .. '[' .. describe(G, keys, v, numbering) .. ']' end
    end
  end
  return table.concat(code, '\n')
end

-- A part without open ends is numbered from the tensor that gives the least description.
local function describe_closed(G, keys, part)
  local best
  table.sort(part)
  for _, v in ipairs(part) do
    local numbering = { count = 0, of = {} }
    local code = describe(G, keys, v, numbering)
    if not best or code < best.code then best = { code = code, of = numbering.of, first = part[1] } end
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

-- The canonical name: two graphs are equal if and only if their keys are.  Then the i-th
-- tensors in  .order  correspond to each other.
function Graph:key()
  if self.code then return self.code end
  local keys, numbering = {}, { count = 0, of = {} }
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

-- ---------------------------------------------------------------- from a network
--   reader  .graph         what has been read so far
--           .number[n]     the number of a tensor n of the network
--           .turned[n]     is it read with its two ends exchanged?
--           .through[l]    the leg at the other end of a wire cell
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
    local flat, tall = seen.left or seen.right, seen.up or seen.down
    if not flat == not tall then return label, bar, false end
  end
  return base, bar ~= conjugate, turned
end

local OTHER = { left = 'right', right = 'left', up = 'down', down = 'up' }
function Reader:port(l)
  local word = self.turned[l.node] and OTHER[l.port] or l.port
  return word .. (l.index > 1 and l.index or '')
end

-- Is this leg a port of its tensor?  A string that ends at a tensor holds on to it with a leg
-- that is none; and a hidden leg means that there is no wire, whatever lies in between.
function Reader:is_port(l)
  if l.string and l.port == 'string' then return false end
  while l.to do
    l = self.through[l.to]
    if not l then return true end
  end
  return not l.hidden
end

function Reader:read_tensors(net)
  for _, n in ipairs(net.nodes) do
    if n.dots then S.fail('the dots do not repeat a column') end
    if n.kind == 'tensor' then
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

-- what is at the far end of the wire that begins with a leg, through all wire cells
function Reader:far_end(l)
  local seen = {}
  while l and not seen[l] do
    seen[l] = true
    if not l.to then return not l.hidden and self:open_end(l) or nil end
    l = l.to
    if self.number[l.node] then return self:tensor_end(l) end
    l = self.through[l]
  end
end

function Reader:read_wires(net)
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    if self.number[n] then
      local far = self:far_end(l)
      if far then self.graph:join(self:tensor_end(l), far) end
    elseif not l.to and self.through[l] and not l.hidden then     -- a wire without a tensor
      local far = self:far_end(self.through[l])
      if far and is_open(far) then self.graph:join(self:open_end(l), far) end
    end
  end end
end

-- the legs of the wire cells on a circle that begins with l, if it is one
function Reader:circle(l)
  local legs, x = {}, l
  repeat
    local y = self.through[x]
    legs[#legs + 1] = x
    legs[#legs + 1] = y
    x = y.to
    if not x or not self.through[x] then return nil end
  until x == l
  return legs
end

function Reader:read_circles()
  local done = {}
  for l in pairs(self.through) do
    local legs = not done[l] and self:circle(l)
    if legs then
      self.graph.loops = self.graph.loops + 1
      for _, m in ipairs(legs) do done[m] = true end
    end
  end
end

function Graph.of(net)
  local reader = setmetatable({ graph = Graph.new(), number = {}, turned = {}, through = {} }, Reader)
  for _, n in ipairs(net.nodes) do for _, p in ipairs(n.pairs or {}) do
    reader.through[p[1]], reader.through[p[2]] = p[2], p[1]
  end end
  reader:read_tensors(net)
  reader:read_wires(net)
  reader:read_circles()
  return reader.graph
end

return Graph
