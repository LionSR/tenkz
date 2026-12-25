-- The label of a tensor lies in its shape, with its indices, and the shape is not larger than need be.  A cut
-- through the tensor does not run over it, and a matrix at the end of two rows is free of the tensors beside it.
-- The widths, heights and depths of the labels are those that TeX
-- finds, so no TeX is needed.
loadfile 'tex/tenkz2.lua' 'tex/tenkz2.lua'
local N, Source = require_tenkz 'net', require_tenkz 'source'
local Picture, G = require_tenkz 'picture', require_tenkz 'geometry'
local LABELS = {
  { 'X', .91, .68, 0 }, { 'X_1', 1.31, .68, .15 }, { 'X_1^\\dagger', 1.35, .89, .25 }, { '\\Lambda^{-1/2}', 2.05, .89, 0 },
  { '\\widetilde X_1^\\dagger', 1.35, .93, .25 }, { 'Y_{gh}', 1.55, .68, .29 }, { '\\bar A_i', 1.11, .82, .15 },
  { 'V^\\dagger', 1.02, .84, 0 }, { 'W_g^{-1}', 1.98, .86, .29 }, { 'U_{g,h}', 1.7, .68, .29 }, { 'Q_j', 1.17, .68, .29 },
  { '(P_k^A)^\\dagger', 2.2, .93, .3 }, { '(X_g^\\dagger)^{-1}', 2.7, .93, .3 },
}
local world = require_tenkz 'declare'.world ''

-- the code of a picture, and the tensor in it with this label, if there is one
local function drawn(text, label)
  local p = Picture.new(N.elaborate(Source.pictures_in(Source.formula(world, text))[1]))
  for i, t in ipairs(p.texts) do
    if t.text == label[1] then p:measured(i, table.unpack(label, 2)) else p:measured(i, .8, .68, 0) end
  end
  local code = p:code()
  for _, n in ipairs(p.net.nodes) do if n.text == label[1] then return code, n end end
  return code
end

local function tensor(shape, label)
  return select(2, drawn(('\\tn{ %s : %s }'):format(label[1], shape), label))
end

-- does a cut from one place to another leave the label free, and is it there on both sides of it?
local function is_spared(label, ends)
  local code = drawn(('\\tn{ %s : wide=3 \\\\ : cut \\on %s }'):format(label[1], ends), label)
  local x, y = code:match '\\tnlabel%[[^]]*%]{([-.%d]+)}{([-.%d]+)}'
  local _, w, h, d = table.unpack(label)
  local parts = 0
  for x1, y1, x2, y2 in code:gmatch '\\tnline%b[]{%(([-.%d]+),([-.%d]+)%)%-%-%(([-.%d]+),([-.%d]+)%)}' do
    parts = parts + 1
    local a, b = { tonumber(x1), tonumber(y1) }, { tonumber(x2), tonumber(y2) }
    if G.segment_meets(a, b, x - w / 2, y - d, x + w / 2, y + h) then return false end
  end
  return parts == 2
end

-- a letter leaves the corners of its box empty, but an index does not
local function is_inside(n, label)
  local _, w, h, d = table.unpack(label)
  local right, up, down = .5 * w - .05, label[1]:find '%^' and .8 * h or .5, d > 0 and .8 * d or -.1
  local x, y = n.tx, n.ty - n.rise
  for _, c in ipairs { { -.5 * w, .5 }, { -.5 * w, .13 }, { right, up }, { right, -down } } do
    if not G.inside_polygon(n.points, x + c[1], y + c[2]) then return false end
  end
  return true
end

local bad, count, shapes = {}, 0, {}
for shape, def in pairs(world.shapes) do if def.points then
  table.move({ shape, shape .. ', wide=2' }, 1, 2, #shapes + 1, shapes)
end end
for _, shape in ipairs(shapes) do
  for _, label in ipairs(LABELS) do
    local n = tensor(shape, label)
    count = count + 1
    if not is_inside(n, label) then bad[#bad + 1] = label[1] .. '  leaves its ' .. shape end
    if label[1]:find '^\\bar' and math.abs(n.w - tensor(shape, { 'A_i', table.unpack(label, 2) }).w) > .1 then
      bad[#bad + 1] = label[1] .. '  has another width than without its bar'
    end
    if n.wide == 1 and n.w > 2 * label[2] + 1.5 then bad[#bad + 1] = ('%s  has a %s that is %.1f wide'):format(label[1], shape, n.w) end
  end
end
for _, label in ipairs(LABELS) do
  for _, ends in ipairs { '(2,.4)..(2,1.6)', '(.5,1)..(3.5,1)', '(1.5,.5)..(2.5,1.5)' } do
    count = count + 1
    if not is_spared(label, ends) then bad[#bad + 1] = ('the cut  %s  runs over  %s'):format(ends, label[1]) end
  end
end
-- a name on the left or right of an upright arrow stands beside its middle
for _, side in ipairs { 'left', 'right' } do
  local code = drawn('\\tn[lattice]{ N : arrow, ' .. side .. ' \\on (1,1)..(1,5) }', { 'N', .8, .7, 0 })
  local x, y1, y2 = code:match '\\tnline%b[]{%(([-.%d]+),([-.%d]+)%)%-%-%([-.%d]+,([-.%d]+)%)}'
  local tx, ty = code:match '\\tntext%[[^]]*%]{([-.%d]+)}{([-.%d]+)}'
  count = count + 1
  if (tonumber(tx) < tonumber(x)) ~= (side == 'left') or math.abs(ty - (y1 + y2) / 2) > .5 then
    bad[#bad + 1] = 'the name on the ' .. side .. ' of an arrow is not beside its middle'
  end
end
local function box(n) return { n.x - n.w / 2, n.y - n.h / 2, n.x + n.w / 2, n.y + n.h / 2 } end
for _, wide in ipairs { .8, 2, 4, 7 } do for _, text in ipairs { '(X & A \\\\ & B', 'A & X) \\\\ B & ',
  '(X : tall=3 & A \\\\ & u \\\\ & B', 'A & X) & (X & A \\\\ B & & & B' } do
  local p = Picture.new(N.elaborate(Source.pictures_in(Source.formula(world, '\\tn{ ' .. text .. ' }'))[1]))
  for i, t in ipairs(p.texts) do p:measured(i, t.text == 'X' and wide or .8, .7, 0) end
  p:code()
  local nodes = p.net.nodes
  for i, n in ipairs(nodes) do for j = 1, i - 1 do
    local m = nodes[j]
    count = count + 1
    if n.text ~= '' and m.text ~= '' and G.overlap(box(n), box(m), 0) then
      bad[#bad + 1] = ('%s  runs over  %s  in  %s'):format(n.text, m.text, text)
    end
  end end
end end
print(table.concat(bad, '\n'))
print(('labels: %d in polygons, cut or on bent wires, %d do not fit'):format(count, #bad))
os.exit(#bad == 0)
