-- tenkz2, tubes: wires with a width.
--
--   tube=1     the wire is a tube: only its two sides are drawn, in the style of the wire
--   ribbon=1   the wire runs in the middle of a ribbon, a gray surface
--
-- Both are words of a style and may stand wherever a style may:  \wire a, b : tube=1.2 ,
-- wire[ribbon, red] ,  bond[tube] .  With  fill=blue!10  the inside has a colour.
--
-- The sides of all tubes are drawn first and then all insides, so that tubes which meet are
-- open to each other.  At a tensor a tube ends round, at an open end it is cut straight.
local S = require_tenkz 'syntax'
local G = require_tenkz 'geometry'
local Pen = require_tenkz 'pen'
local M = require_tenkz 'measure'
local Tube = {}
local WORDS = { tube = 'tube', ribbon = 'ribbon' }
local chain, pt = Pen.chain, G.pt

-- the width of a wire with this style, 0 for a line; the kind of the tube, and its colour inside
function Tube.of(style)
  local width, kind, fill, inside = 0, nil, nil, nil
  for _, o in ipairs(style and S.options(style) or {}) do
    if WORDS[o.key] then
      kind = o.key
      width = tonumber(o.value or 1) or S.fail('%s=%s is not a number', o.key, o.value)
    elseif o.key == 'fill' then fill = o.value end
  end
  if kind == 'ribbon' then inside = 'gray!' .. M.ribbon .. '!paper' end
  return width, kind, fill or inside
end

-- Draws the path of a wire;  first  and  last : does it end at a tensor there?
function Tube.draw(pen, depth, path, style, first, last)
  local width, kind, fill = Tube.of(style)
  if width == 0 then return pen:wire(depth, path, style) end
  local outer = kind == 'tube' and style or nil
  local function both(way, cap)
    pen:stroke(depth - .3, 'tnsides', chain(outer, cap), width, way)
    pen:stroke(depth - .2, 'tninside', chain(fill and 'color=' .. fill, cap), width, way)
  end
  local function round(p) both(pt(p) .. '--' .. pt(p), 'line cap=round') end
  both(path:tikz())
  if first then round(path:first()) end
  if last then round(path:last()) end
  if kind == 'ribbon' then pen:wire(depth, path, chain(style, fill and 'fill=none')) end
end

return Tube
