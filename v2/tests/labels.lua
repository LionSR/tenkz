-- The label of a tensor lies in its shape, with its indices, and the shape is not larger than need be.  The
-- widths, heights and depths of the labels are those that TeX finds, so no TeX is needed.
loadfile 'tex/tenkz2.lua' 'tex/tenkz2.lua'
local N, Source = require_tenkz 'net', require_tenkz 'source'
local Picture, G = require_tenkz 'picture', require_tenkz 'geometry'
local LABELS = {
  { 'X', .91, .68, 0 }, { 'X_1', 1.31, .68, .15 }, { 'X_1^\\dagger', 1.35, .89, .25 }, { '\\Lambda^{-1/2}', 2.05, .89, 0 },
  { '\\widetilde X_1^\\dagger', 1.35, .93, .25 }, { 'Y_{gh}', 1.55, .68, .29 }, { '\\bar A_i', 1.11, .82, .15 },
  { 'V^\\dagger', 1.02, .84, 0 }, { 'W_g^{-1}', 1.98, .86, .29 }, { 'U_{g,h}', 1.7, .68, .29 }, { 'Q_j', 1.17, .68, .29 },
}
local world = require_tenkz 'declare'.world ''

-- the tensor of a picture, as it is drawn
local function tensor(shape, label)
  local text = ('\\tn{ %s : %s }'):format(label[1], shape)
  local p = Picture.new(N.elaborate(Source.pictures_in(Source.formula(world, text))[1]))
  for i, t in ipairs(p.texts) do
    if t.text == label[1] then p:measured(i, table.unpack(label, 2)) else p:measured(i, .8, .68, 0) end
  end
  p:code()
  for _, n in ipairs(p.net.nodes) do if n.text == label[1] then return n end end
end

-- a letter leaves the corners of its box empty, but an index does not
local function is_inside(n, label)
  local _, w, h, d = table.unpack(label)
  local right, up, down = .45 * w, label[1]:find '%^' and .8 * h or .5, d > 0 and .8 * d or -.1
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
print(table.concat(bad, '\n'))
print(('labels: %d in polygons, %d do not fit'):format(count, #bad))
os.exit(#bad == 0)
