-- tenkz2, doubts: what a picture says and its author can hardly mean.
--
-- Nothing here is an error, and the picture is drawn as it is written.  A doubt is one sentence that says
-- what is strange and what to write instead.  TeX gives a warning for each, and  tn check --strict  fails.
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local W = require_tenkz 'world'
local Neighbour = require_tenkz 'neighbour'
local Doubt = {}

-- Do these two legs make one straight line?
local function straight(legs) return #legs == 2 and Space.same(legs[1].dir, Space.neg(legs[2].dir)) end

-- A dot copies an index to all its legs, so with one before it and one behind it is nothing but the wire.
local function idle_copies(net, say)
  for _, n in ipairs(net.nodes) do
    if n.type and n.type.name == 'copy' and straight(n.legs) then
      say('the dot  %s  has two legs and is only a piece of wire;  up  or  down  gives it a third', n.text)
    end
  end
end

-- the letter of a name with an index:  A  of  A_1 , nil for  A
local function letter(text) return text:match '^(\\?%a+)%s*_' end

-- A name without a declaration beside the same letter with another index that has one.
local function forgotten_names(net, say)
  local declared, names = {}, net.world.names[net.scope]
  for _, n in ipairs(net.nodes) do
    local a = n.type and letter(n.text)
    if a and W.named(net.world, net.scope, n.text) then declared[a] = declared[a] or n end
  end
  for _, n in ipairs(names and net.nodes or {}) do
    local a = n.type and letter(n.text)
    if a and declared[a] and declared[a].type ~= n.type and not W.named(net.world, net.scope, n.text) then
      say('%s  is not declared, but  %s  is, and they look different', n.text, declared[a].text)
    end
  end
end

-- Is one of these legs at the other end of the line on which l is?
local function has_other_end(legs, l)
  local a, p = Space.axis(l.dir), Space.place(l)
  for _, m in ipairs(legs) do
    local q = Space.place(m)
    q[a] = p[a]
    if Space.same(m.dir, Space.neg(l.dir)) and Space.same(p, q) then return true end
  end
end

-- A trace joins the two ends of a row.  Without a leg at one of them it leaves the other open.
local function half_closed(net, say)
  for _, l in ipairs(net.open) do
    if net.periodic[Space.axis(l.dir)] and not l.outer and not has_other_end(net.open, l) then
      say('the trace leaves the leg  %s  of  %s  open:  no leg at the other end',
        l.word or '', l.node.text or '')
    end
  end
end

local function is_ket(n) return S.is_vector(n.text) and n.text:find '\\rangle' ~= nil end
local function is_bra(n) return S.is_vector(n.text) and n.text:find '\\langle' ~= nil end

-- A ket joined to a bra below it is the number  <a|b> , though it reads as  |b><a|  unless time runs down.
local function vectors_in_a_column(net, say)
  local V, time = net.V, net.time
  if time.axis == V and time.sign < 0 then return end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(is_ket(n) and n.legs or {}) do
    local m = l.to and l.to.node
    if m and is_bra(m) and Space.axis(l.dir) == V and l.dir[V] < 0 then
      say('%s  above  %s  is a number;  : up  and  : down  behind them make an operator', n.text, m.text)
    end
  end end
end

local function is_joined(n)
  for _, l in ipairs(n.legs) do if l.link then return true end end
end

-- A circle with a cross is one half of a controlled gate, and without a line to its control it is an  X .
local function targets_without_control(net, say)
  for _, n in ipairs(net.nodes) do
    if n.look.target and n.look.link ~= 'none' and not is_joined(n) then
      say('%s  has no control at its time;  link=none  behind it says that it needs none', n.text)
    end
  end
end

-- the doubts about a network, in no order that means something, each once
function Doubt.about(net)
  local out, seen = {}, {}
  local function say(...)
    local text = select('#', ...) == 1 and ... or string.format(...)
    if not seen[text] then seen[text], out[#out + 1] = true, text end
  end
  local open = Neighbour.unanswered(net)
  if open then say(open) end
  idle_copies(net, say)
  forgotten_names(net, say)
  half_closed(net, say)
  vectors_in_a_column(net, say)
  targets_without_control(net, say)
  return out
end

return Doubt
