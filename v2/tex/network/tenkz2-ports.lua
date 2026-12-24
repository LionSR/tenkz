-- tenkz2, ports: the legs a type gives to a tensor, and what a cell says about its legs.
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local Ports = {}

-- take one leg from a tensor, or all with a word
function Ports.remove(n, what)
  for i = #n.legs, 1, -1 do
    if n.legs[i] == what or n.legs[i].word == what then table.remove(n.legs, i) end
  end
end

-- its legs with a word
function Ports.with(n, word)
  local out = {}
  for _, l in ipairs(n.legs) do if l.word == word then out[#out + 1] = l end end
  return out
end

-- ---------------------------------------------------------------- what a cell says
-- the text of a leg;  >i  <i  /i  put an arrow or a stroke on it
function Ports.write(l, text)
  local mark, rest = text:match('^([<>/])%s*(.*)$')
  if mark then l.arrow, text = mark, rest end
  l.label = text ~= '' and text or nil
end

-- The legs of  n  that  up  or  up_{1,4}  calls; the first and the fourth are added if they are not there.
function Ports.called(n, text)
  local word, _, which = S.leg(text)
  local there = Ports.with(n, word)
  if not which then return there end
  local port = there[1] and there[1].port or word
  local by, lines, chosen = {}, Space.face(n, port, Space.direction(word, n.V), '*'), {}
  for _, l in ipairs(there) do by[Space.line_of(l)] = l end
  for i, k in ipairs(Number.values(which)) do
    chosen[i] = by[k] or lines[k] or S.fail('%s  of  %s:  there is no line %g', text, n.text, k)
    if not by[k] then Space.attach(n, { chosen[i] }, word) end
  end
  return chosen
end

-- the legs that an option is for: a side has at least one then, and  up*3  makes them three
local function legs_asked(n, q)
  local word, count = S.leg(q.dir)
  local there = Ports.called(n, q.dir)
  if #there > 0 and not count then return there end
  local first = Ports.with(n, word)[1]
  Ports.remove(n, word)
  local legs = Space.face(n, first and first.port or word, Space.direction(word, n.V), count or '*')
  return Space.attach(n, legs, word)
end

-- Puts other legs in the place of those of a side, in this order.  What was said about the old ones, their
-- names and their looks, is now said about the new ones.
function Ports.replace(n, word, legs)
  local old, said = Ports.with(n, word), {}
  for i, l in ipairs(old) do said[i] = { l.label, l.inner, l.tie } end
  Ports.remove(n, word)
  for i, l in ipairs(legs) do
    local like = old[i] or old[1]
    l.port, l.index, l.arrow, l.sty, l.of_each = like.port, i, like.arrow, like.sty, true
    l.label, l.inner, l.tie = table.unpack(said[i] or {}, 1, 3)
    n.legs[#n.legs + 1] = l
  end
end

-- the legs of a side are numbered along it, without gaps
local function number(n, word)
  local legs, at = Ports.with(n, word), {}
  for _, l in ipairs(legs) do at[l] = { Space.line_of(l), l.index } end
  table.sort(legs, function(l, m)
    local p, q = at[l], at[m]
    return p[1] < q[1] or p[1] == q[1] and p[2] < q[2]
  end)
  for i, l in ipairs(legs) do l.index = i end
end

-- up=i  names a leg,  up=none  removes it, and  up=@x  ties it to the other  @x .  A name  inside  stands in
-- the tensor and says nothing about the wire.
function Ports.ask(n)
  local some = {}                                  -- the sides of which only some legs are called
  for _, q in ipairs(n.asked) do
    local legs, side = legs_asked(n, q), S.leg(q.dir)
    if side ~= q.dir then
      some[side] = true
      for _, l in ipairs(q.style and legs or {}) do l.sty = W.chain(l.sty, q.style) end
    end
    if q.value == 'none' then
      for _, l in ipairs(legs) do Ports.remove(n, l) end
    else
      for i, text in ipairs(S.list(q.value or '')) do
        local l = legs[i]
        if l and q.inside then l.inner = text ~= '' and text or nil
        elseif l and text:sub(1, 1) == '@' then l.tie = text
        elseif l then Ports.write(l, text) end
      end
    end
  end
  for side in pairs(some) do number(n, side) end
end

return Ports
