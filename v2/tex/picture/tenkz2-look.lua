-- tenkz2, looks: how everything in a picture looks.  What theme, type, name, cell and line say about it is
-- put together here and nowhere else: a network knows no theme, and who draws finds all of it done.
--
--   net     .st                   the looks of the picture in its theme                   (see theme)
--   node    .look .sty .tinted    its words and TikZ styles, now with the theme;  .look.tint  is a colour
--           .mark                 the direction of the corner in which it has a mark
--   remark  .look .sty .tinted    the same
--   line    .style                of its wires
--           .side .label_style    of its texts, and on which side of it they stand
--           .written              the operators of a string are large enough for its name
--   leg     .style                of its wire, from everything that this wire meets
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Way = require_tenkz 'way'
local W = require_tenkz 'world'
local Theme = require_tenkz 'theme'
local Look = {}
local chain = W.chain

-- ---------------------------------------------------------------- one thing
-- The network has read what is said about a thing without the theme.  With it only the words may change that
-- a theme can say; all others have done their work.  Gives all words.
local function dress(net, n)
  local new = { text = n.text, time = n.time, words = n.words, untyped = n.untyped }
  new.look, new.sty, new.asked = {}, {}, {}
  Theme.dress(net.world, new, n.said, net.st)
  for word in pairs(Theme.LOOK) do n.look[word] = new.look[word] end
  n.look.tint, n.sty, n.tinted = W.colour(n.look.tint), new.sty, new.tinted
  return new.look
end

-- the direction of a leg; if the tensor is read the other way round, its legs have changed their words
local function direction(n, word)
  local v, out = Space.direction(word, n.V), { 0, 0, 0 }
  for name, d in pairs(Space.DIR) do
    local c = v[1] * d[1] + v[2] * d[2] + v[3] * d[3]
    if c > 0 then out = Space.add(out, Space.DIR[n.swapped and n.swapped[name] or name], c) end
  end
  return out
end

local function tensor(net, n)
  local whole = dress(net, n)
  if S.is_vector(n.text) or whole.remark == 'text' then n.look.shape = n.look.shape or 'plain' end
  if n.over_line then n.sty.label = chain('fill=paper', n.sty.label) end
  local mark = n.look.mark
  if mark and mark ~= 'none' and n.kind == 'tensor' and not n.cap then n.mark = direction(n, mark) end
end

local function wire_cell(n)
  local look, sty = n.look, n.sty
  look.tint = W.colour(look.tint)
  sty.wire, sty.tensor = chain(look.tint, sty.tensor, sty.wire), nil
end

local function remark(net, n)
  dress(net, n)
  for _, q in ipairs(n.asked) do n.look.label = q.dir end      -- it has no legs, so  left  is a side
end

-- ---------------------------------------------------------------- lines
local function line(net, s)
  local look, sty = s.look, s.sty
  look.tint = W.colour(look.tint)
  s.side, s.label_style = look.label, chain(look.tint and 'text=' .. look.tint, sty.label)
  for _, q in ipairs(s.asked) do s.side = q.dir end
  s.style = chain(look.tint, sty.wire, sty.tensor)
  for mark in ('></'):gmatch '.' do if look[mark] then s.style = chain(s.style, mark) end end
  for _, l in pairs { first = s.first, last = s.last, table.unpack(s.pieces) } do l.sty = s.style end
end

-- Of the styles of a string those of lines,  dashes , heavy , -> , are for it, the others for its operators.
local LINE = S.set 'dashes dots heavy wavy double tube ribbon'
local function sort_styles(list)
  local own, others = {}, {}
  for _, word in ipairs(S.list(list)) do
    local to = (LINE[word:match '^%a+'] or word:find '^%p*%-%p*$') and own or others
    to[#to + 1] = word
  end
  return table.concat(own, ','), table.concat(others, ',')
end

-- the colour that a style names
local function colour_in(w, style)
  for _, o in ipairs(S.options(style or '')) do if w.colours[o.key] and not o.value then return o.key end end
end

-- the k-th string of a picture; strings have different colours if nothing is said
local function string(net, s, k)
  dress(net, s)
  local look, sty, common, own = s.look, s.sty, net.st.sty.string, nil
  look.tint = look.tint or colour_in(net.world, common) or W.colour(tostring(k - 1))
  own, sty.tensor = sort_styles(sty.tensor)
  s.style = chain(common, look.tint, sty.string, sty.bond, own)
  s.written = (net.world.shapes[look.shape] or {}).class == 'label'
end

local function operator(n)
  n.look, n.sty, n.tinted = n.line.look, n.line.sty, true
  if not n.line.written then n.text = '' end
end

-- ---------------------------------------------------------------- wires
-- what a tensor says about its leg holds along the whole wire, also through gates it passes
local function along(l, style, seen)
  local function passed()
    if l.beyond then return l.beyond end           -- a tensor stands on the wire
    if not l.node.look.passes then return Way.across(l) end
    for _, m in ipairs(l.node.legs) do if m.word == 'right' then return m end end
  end
  while l and not seen[l] do
    seen[l] = true
    l.style = chain(l.style, style)
    l = l.to
    if not l then return end
    seen[l] = true
    l.style = chain(l.style, style)
    l = passed()
  end
end

-- A string looks as it was told, every other wire as its tensors say.
local UPRIGHT = S.set 'up down inner'
local function wires(net)
  local sty, seen = net.st.sty, {}                 -- a style goes over a wire once
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local s = Way.line(l)
    if l.word and not (s and s.acts) then
      local word = l.on and l.on.from.word or l.word
      local class = not n.line and (UPRIGHT[word] and 'physical' or 'bond')
      local style = chain(class and sty[class], class and sty[l.word], l.typed, n.sty.wire,
                          class and n.sty[class], n.sty[l.word], l.sty)
      if style then
        seen[style] = seen[style] or {}
        along(l, style, seen[style])
      end
    end
  end end
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.legs) do
    local s = Way.line(l)
    if s and s.acts then l.style = s.style end
  end end
end

-- ---------------------------------------------------------------- paint
-- paint: what is there gets another look, and so does what a line with this word runs through
local function paint(net)
  local function tensor(n, look, style)
    n.look.tint, n.tinted = look.tint or n.look.tint, n.tinted or look.tint ~= nil
    n.sty.tensor = chain(n.sty.tensor, style)
  end
  for _, s in ipairs(net.drawn) do for n in pairs(s.painted or {}) do tensor(n, s.look) end end
  for _, mark in ipairs(net.remarks) do if mark.look.remark == 'paint' then
    local seen, style = {}, chain(mark.look.tint, mark.sty.wire, mark.sty.tensor)
    for _, n in ipairs(net.nodes) do
      for _, l in ipairs(n.legs) do if mark.wires[l] then along(l, style, seen) end end
      if mark.tensors[n] then tensor(n, mark.look, mark.sty.tensor) end
    end
  end end
end

-- ---------------------------------------------------------------- the whole picture
function Look.find(net)
  local strings = 0
  net.st = Theme.of_picture(net.world, net.opt.theme, net.looks)
  for _, s in ipairs(net.drawn) do
    if s.acts then
      strings = strings + 1
      string(net, s, strings)
    else line(net, s) end
  end
  for _, n in ipairs(net.nodes) do
    if n.line then operator(n) elseif n.said then tensor(net, n) else wire_cell(n) end
  end
  for _, n in ipairs(net.remarks) do remark(net, n) end
  wires(net)
  paint(net)
end

return Look
