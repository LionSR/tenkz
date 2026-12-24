-- tenkz2, tubes: wires with a width.
--
--   tube=1     the wire is a tube: only its two sides are drawn, in the style of the wire
--   double     a narrow tube, for two wires side by side;  classical  in a circuit, for one of bits
--   ribbon=1   the wire runs in the middle of a ribbon, a gray surface
--
-- They are words of a style and may stand wherever a style may:  \wire a, b : tube=1.2 ,
-- wire[ribbon, red] ,  bond[tube] .  With  fill=blue!10  the inside has a colour.
--
-- The sides of all tubes are drawn first and then all insides, so that tubes which meet are
-- open to each other.  At a tensor a tube ends round; at an open end, and where it is drawn shorter,
-- it is cut straight.
local S = require_tenkz 'syntax'
local G = require_tenkz 'geometry'
local Pen = require_tenkz 'pen'
local W = require_tenkz 'world'
local M = require_tenkz 'measure'
local Tube = {}
local WIDTH = { tube = 1, double = M.double, classical = M.double, ribbon = 1 }
local chain, pt = W.chain, G.pt

-- the width of a wire with this style, 0 for a line; its kind, its colour inside and the other words
function Tube.of(style)
  local width, kind, fill, others = 0, nil, nil, {}
  for _, o in ipairs(style and S.options(style) or {}) do
    if WIDTH[o.key] then
      kind = o.key
      width = tonumber(o.value or WIDTH[kind]) or S.fail('%s=%s is not a number', kind, o.value)
    elseif o.key == 'fill' then fill = o.value
    else others[#others + 1] = o.text end
  end
  if kind == 'ribbon' then fill = fill or 'gray!' .. M.ribbon .. '!paper' end
  return width, kind, fill, table.concat(others, ',')
end

-- Draws the path of a wire;  first  and  last : does it end at a tensor there?
function Tube.draw(pen, depth, path, style, first, last)
  local width, kind, fill, others = Tube.of(style)
  if width == 0 then return pen:wire(depth, path, style) end
  local outer = kind ~= 'ribbon' and others or nil
  local function both(way, cap)
    pen:stroke(depth - .3, 'tnsides', chain(outer, cap), width, way)
    pen:stroke(depth - .2, 'tninside', chain(fill and 'color=' .. fill, cap), width, way)
  end
  local function round(p) both(pt(p) .. '--' .. pt(p), 'line cap=round') end
  both(path:tikz())
  local shorter = others:find 'shorten'
  if first and not shorter then round(path:first()) end
  if last and not shorter then round(path:last()) end
  if kind == 'ribbon' then pen:wire(depth, path, others) end
end

return Tube
