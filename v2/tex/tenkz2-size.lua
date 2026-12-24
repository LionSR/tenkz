-- tenkz2, sizes: which texts TeX must measure, and the room of every tensor in em.
local S = require_tenkz 'syntax'
local Spell = require_tenkz 'spell'
local Space = require_tenkz 'space'
local G = require_tenkz 'geometry'
local M = require_tenkz 'measure'
local Size = {}
local max, min, abs = math.max, math.min, math.abs

-- ---------------------------------------------------------------- shapes
local function default_shape(net, n)
  if n.bend or n.look.fan then return 'round' end
  if net.opt.plane or net.opt.map then return 'round' end      -- in a plane, on a circle
  for _, l in ipairs(n.legs) do                    -- a tensor on a line is round, others are boxes
    if l.word and (l.word:match '^up' or l.word:match '^down') then return 'box' end
  end
  return 'round'
end

-- .shape .def .class  of a tensor;  .beside  is the side of a label that stands outside
local function choose_shape(net, n)
  n.shape = n.look.shape or net.st.shape or default_shape(net, n)
  n.def = net.world.shapes[n.shape] or Spell.fail('shape', n.shape, net.world.shapes)
  n.class = n.def.class
  local where = n.look.label
  if n.class == 'label' then
    if where == 'none' then n.text = '' end
    if where and where ~= 'none' and where ~= 'inside' then n.beside = where end
  elseif n.text ~= '' and where ~= 'none' then n.beside = where or 'auto' end
end

-- ---------------------------------------------------------------- texts to measure
-- A list of { style, text }: T is the size of labels, S the smaller size of everything else.
-- Measured sizes are kept as  sizes[style .. text] = { w, h, d }.
function Size.texts(net)
  local list, seen = {}, {}
  local function add(style, text)
    if not text or text == '' or seen[style .. text] then return end
    seen[style .. text] = true
    list[#list + 1] = { style = style, text = text }
  end
  for _, n in ipairs(net.nodes) do
    if n.kind == 'tensor' or n.kind == 'text' then
      choose_shape(net, n)
      if n.class == 'label' or n.beside then add('T', n.text) end
      if n.class == 'label' and not n.beside then add('T', S.nucleus(n.text)) end
    elseif n.dots then add('T', n.text) end
    add('S', n.look.note)
    for _, l in ipairs(n.legs) do add('S', l.label); add('S', l.inner) end
  end
  for _, line in ipairs(net.drawn) do add('S', line.text) end
  for _, m in ipairs(net.remarks) do
    add(m.look.remark == 'text' and 'T' or 'S', m.text)
    for _, letter in ipairs(m.corner_texts or {}) do add('S', letter) end
  end
  add('S', net.opt.title)
  add('S', net.opt.caption)
  return list
end

-- ---------------------------------------------------------------- the room of a tensor
-- A line of labels stands on one height, which is that of their nuclei, or on the axis; returns the size a
-- cell needs for this label.
local function raise_label(n, sizes)
  local m, k = sizes['T' .. n.text], sizes['T' .. S.nucleus(n.text)]
  if not (m and k) then return 0 end
  local nucleus, whole = (k.h - k.d) / 2, (m.h - m.d) / 2
  n.rise = n.def.axis and M.axis or nucleus + M.cell.raise * (whole - nucleus)
  return 2 * (max(m.h - n.rise, m.d + n.rise) + M.cell.lid)
end

-- the corners of a text are mostly empty: from its middle to where there is ink
local function to_corner(m) return .42 * m.w, .3 * (m.h + m.d) end

-- a polygon grows until its label fits
local function grow_polygon(n, m, size)
  if n.wide > 1 or n.tall > 1 then return size, size end
  local a, b = to_corner(m)
  for step = 0, 56 do
    local w, h = (1.2 + .05 * step) * size, min(1.2 + .05 * step, 1.35) * size
    local q = G.polygon(n.def, w, h)
    local x, y = G.middle(q)
    local fits = true
    for _, c in ipairs { { a, b }, { -a, b }, { a, -b }, { -a, -b } } do
      fits = fits and G.inside_polygon(q, x + c[1], y + c[2])
    end
    if fits then return w, h end
  end
  return 4 * size, 1.35 * size
end

-- the air beside a label; between half circles the corners of a high one need more
local function air_beside(n, m, high)
  local r, q = high / 2, (m.h + m.d) / 2
  if n.class ~= 'label' or n.shape ~= 'round' or q >= r then return M.cell.air end
  return max(M.cell.air, 2 * (r - math.sqrt(r * r - q * q)) + M.cell.corner)
end

-- does a text fit into a circle with this radius?
local function in_circle(m, r)
  local a, b = to_corner(m)
  r = r - M.cell.round
  return m.w / 2 <= r and a * a + b * b <= r * r
end

-- a block of g sites is larger than a site, but only by the root of g, so that its legs are seen
local function room_of_block(n, w, h)
  return w * math.sqrt(n.grain[1]), h * math.sqrt(n.grain[2])
end

local function room_of_label(n, sizes, size)
  if n.beside then return size, size end
  local m = sizes['T' .. n.text] or { w = 0, h = 0, d = 0 }
  if n.kind == 'text' then return m.w + M.cell.text, max(size, m.h + m.d + M.cell.line) end
  if n.def.points then return grow_polygon(n, m, size) end
  local high = S.is_words(n.text) and max(size, m.h + m.d + M.cell.words) or size
  if n.def.text then return m.w + M.cell.text, high end
  local wide = m.w + air_beside(n, m, high)
  if n.single then return room_of_block(n, max(size, wide / math.sqrt(n.grain[1])), high) end
  local fits = wide < M.cell.usual * size or n.shape == 'round' and in_circle(m, high / 2)
  return fits and size or wide, high
end

-- wires that change their columns, or rows: the further one goes, the longer the cell
function Size.across(size, far) return size * (M.cross + M.further * far) end
local function room_across(n, size)
  local far, across = 0, n.wire.sideways and n.V or 1
  for _, p in ipairs(n.pairs) do
    far = max(far, abs(Space.middle(p[1])[across] - Space.middle(p[2])[across]))
  end
  local long = Size.across(size, far)
  if n.wire.sideways then return long, 1 end
  return 1, long
end

local USUAL = 1.5                                  -- the size of a tensor for which shapes are declared
local function room(n, sizes, st)
  local size = st.size
  if n.class == 'label' then return room_of_label(n, sizes, size)
  elseif n.class == 'dot' then return st.dot, st.dot
  elseif n.class then                              -- AxB, where * is as large as the cells
    local a, b = n.class:match '^(.-)x(.*)$'
    return (tonumber(a) or USUAL) * size / USUAL, (tonumber(b) or USUAL) * size / USUAL
  elseif n.dots then
    local m = sizes['T' .. n.text] or { w = 1 }
    return m.w + M.cell.line, n.text == '\\vdots' and M.cell.vdots or M.cell.dots
  elseif n.perm or n.arches then return room_across(n, size)
  elseif n.curved then return M.cell.curved * size, M.cell.curved * size end
  return 0, 0
end

-- size=2  is the height of a tensor with a label and the width of every other one
local function given_size(n)
  local k = tonumber(n.look.size) or S.fail('size=%s is not a number', n.look.size)
  if n.class == 'label' and not n.beside and not n.def.points then n.w, n.h = n.w - n.h + k, k
  else n.w, n.h = k, k * n.h / n.w end
end

-- The names of the legs in a tensor stand at its sides, and the label between them, or above and below them
-- if no name is on its line.   .shift  is how far that is from the middle.
local function room_for_names(n, sizes)
  local wide, beside, found = { left = 0, right = 0 }, false, false
  local middle = Space.middle(n)
  for _, l in ipairs(n.legs) do if l.inner and wide[l.word] then
    wide[l.word], found = max(wide[l.word], sizes['S' .. l.inner].w + M.cell.name), true
    beside = beside or abs(Space.place(l)[n.V] - middle[n.V]) < .25
  end end
  if not found then return end
  local label = sizes['T' .. n.text] or { w = 0 }
  n.w = max(n.w, wide.left + wide.right + (beside and label.w + 2 * M.cell.name or M.cell.names))
  n.shift = beside and (wide.left - wide.right) / 2 or 0
end

-- .w .h .rise  of every tensor.  The cells become large enough for all labels; words make only
-- their own cell larger.
function Size.tensors(net, sizes)
  local st = net.st
  local size = st.size
  for _, n in ipairs(net.nodes) do
    n.rise = 0
    local words = S.is_words(n.text) and sizes['T' .. n.text]
    if words then n.rise = (words.h - words.d) / 2
    elseif n.class == 'label' and not n.beside then size = max(size, raise_label(n, sizes)) end
  end
  st.size = size
  for _, n in ipairs(net.nodes) do
    n.w, n.h = room(n, sizes, st)
    if n.class == 'label' then room_for_names(n, sizes) end
    if n.look.size and n.class then given_size(n) end
  end
end

return Size
