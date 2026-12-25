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

-- its legs with a word by their lines
local function by_line(n, word)
  local by = {}
  for _, l in ipairs(Ports.with(n, word)) do by[Space.line_of(l)] = l end
  return by
end

-- The legs of  n  that  up  or  up_{1,4}  calls; the first and the fourth are added if they are not there.
function Ports.called(n, text)
  local word, _, which = S.leg(text)
  local there = Ports.with(n, word)
  if not which then return there end
  local port = there[1] and there[1].port or word
  local by, lines, chosen = by_line(n, word), Space.face(n, port, Space.direction(word, n.V), '*'), {}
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
    l.port, l.index, l.arrow, l.of_each = like.port, i, like.arrow, true
    l.typed, l.sty = like.typed, like.sty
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

-- Gives a tensor the legs of one port of its type, see world, with this word:  .typed  is the look they have
-- by it.
function Ports.give(n, port, word)
  local legs
  if port.which then legs = Ports.called(n, word .. '_{' .. port.which .. '}')
  else
    legs = Space.attach(n, Space.face(n, port.name, Space.direction(word, n.V), port.count), word)
    for _, l in ipairs(legs) do l.of_each = port.count == '*' end
  end
  for _, l in ipairs(legs) do
    l.arrow, l.typed = port.arrow or l.arrow, W.chain(l.typed, port.style)
  end
  if port.which then number(n, word) end
end

-- up_2[red]  in the cell or where a name is declared: the look of one leg, if it is there
local function dress(n)
  for _, k in ipairs(S.sorted(n.sty)) do
    local word, _, which = S.leg(k)
    local by = which and by_line(n, word)
    for _, line in ipairs(which and Number.values(which) or {}) do
      if by[line] then by[line].sty = W.chain(by[line].sty, n.sty[k]) end
    end
  end
end

-- does the cell say  up=none ?
function Ports.refused(n, word)
  for _, q in ipairs(n.asked) do if q.value == 'none' and q.dir == word then return true end end
  return false
end

-- the names in  up={i,j}  for the legs there
local function names_in(n, q, legs)
  local list = S.list(q.value or '')
  if #list > #legs then
    S.fail('%s={%s}  of  %s:  more names than legs;  %s*%d  makes as many legs, and  %s=%s  is one name',
      q.dir, q.value, n.text, S.leg(q.dir), #list, q.dir, table.concat(list))
  end
  return list
end

-- up=i  names a leg,  up=none  removes it, and  up=@x  ties it to the other  @x .  A name  inside  stands in
-- the tensor and says nothing about the wire.
function Ports.ask(n)
  local some = {}                                  -- the sides of which only some legs are called
  for _, q in ipairs(n.asked) do
    local legs, side = legs_asked(n, q), S.leg(q.dir)
    if side ~= q.dir then some[side] = true end
    if q.value == 'none' then
      for _, l in ipairs(legs) do Ports.remove(n, l) end
    else
      for i, text in ipairs(names_in(n, q, legs)) do
        local l = legs[i]
        if l and q.inside then l.inner = text ~= '' and text or nil
        elseif l and text:sub(1, 1) == '@' then l.tie = text
        elseif l then Ports.write(l, text) end
      end
    end
  end
  dress(n)
  for side in pairs(some) do number(n, side) end
end

return Ports
