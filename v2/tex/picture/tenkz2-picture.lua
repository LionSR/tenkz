-- tenkz2, pictures: how a network looks.  Everybody else sees only this file of the folder.
--
--   local p = Picture.new(net, more)     with more remarks than the network has, if any
--   p.texts                  the texts that only TeX can measure:  { style =, text = } , see  size
--   p:measured(i, w, h, d)   the width, height and depth of the i-th one in em
--   p:code()                 the picture as TeX code, once all texts are measured
--   p:places()               and then where the tensors stand: .x by the id of their cell
--
-- A picture has a copy of its network, to which layout adds what is true on paper only.  The network itself
-- stays as it is, and may be drawn again.
local G = require_tenkz 'geometry'
local Theme = require_tenkz 'theme'
local Look = require_tenkz 'look'
local Size = require_tenkz 'size'
local Layout = require_tenkz 'layout'
local Pen = require_tenkz 'pen'
local Strand = require_tenkz 'strand'
local Tensor = require_tenkz 'tensor'
local Notes = require_tenkz 'notes'
local Picture = {}
Picture.__index = Picture
local num, pt = G.num, G.pt

-- everything that can be reached from x, except the declarations of the document
local function copy_of(x, world)
  local copies, found = { [world] = world }, {}
  local function copy(t)
    if type(t) ~= 'table' then return t end
    if not copies[t] then copies[t], found[#found + 1] = setmetatable({}, getmetatable(t)), t end
    return copies[t]
  end
  local out = copy(x)
  for _, t in ipairs(found) do                     -- which grows meanwhile
    for k, v in pairs(t) do rawset(copies[t], copy(k), copy(v)) end
  end
  return out
end

-- see above
function Picture.new(net, more)
  local own, first = table.unpack(copy_of({ net, more or {} }, net.world))
  own.remarks = table.move(own.remarks, 1, #own.remarks, #first + 1, first)
  Look.find(own)
  return setmetatable({ net = own, texts = Size.texts(own), sizes = {} }, Picture)
end

-- see above
function Picture:measured(i, w, h, d)
  local t = self.texts[i]
  self.sizes[t.style .. t.text] = { w = w, h = h, d = d }
end

-- see above
function Picture:places()
  local out = {}
  for _, n in ipairs(self.net.nodes) do if n.id then out[n.id] = n.x end end
  return out
end

-- the colours of a theme, as TeX code
function Picture.palette(world, theme)
  local out = {}
  for i, c in ipairs(Theme.palette(world, theme)) do
    out[i] = ('\\definecolor{%s}{HTML}{%s}'):format(c[1], c[2])
  end
  return table.concat(out)
end

-- draw={...} is TikZ code on top; it may use the names of tensors, or  1-2  for a site
local function own_code(pen)
  local code = pen.net.opt.draw
  if type(code) ~= 'string' then return end
  local c = {}
  local function mark(name, p) c[#c + 1] = '\\coordinate(' .. name .. ')at' .. pt(p) .. ';' end
  for _, n in ipairs(pen.net.nodes) do
    local name = n.look.name or not n.floating and num(n.lo[1]) .. '-' .. num(n.hi[pen.net.V])
    if name then
      mark(name, { n.x, n.y })
      for _, l in ipairs(n.legs) do if l.word then mark(name .. ' ' .. l.word, l.e or l.p) end end
    end
  end
  pen:put(Pen.FRONT, table.concat(c) .. code)
end

-- see above
function Picture:code()
  local net, st = self.net, self.net.st
  local frame = Layout.of(net, self.sizes)
  local pen = Pen.new(frame)
  Strand.draw(pen)
  Tensor.draw(pen)
  Notes.write(pen)
  own_code(pen)
  local colours = net.opt.theme and Picture.palette(net.world, net.opt.theme) or ''
  return '\\begin{tnpicture}{' .. num(st.stroke) .. '}{' .. num(st.rounding) .. '}{' .. num(frame.axis)
    .. '}{' .. colours .. '}' .. pen:code() .. '\\end{tnpicture}'
end

return Picture
