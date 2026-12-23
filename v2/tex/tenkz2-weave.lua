-- tenkz2, weaving: where a string crosses another line without a tensor there, one of the two
-- has a gap.
--
--   stroke   .path .style .depth .over     a line, see  strand
--            .string                       the number of its string, if it is one
--
-- A stretch that passes  over  goes above everything and one that passes  under  below.  Of two
-- strings that say nothing, or the same, the one that was written later is above, and of two
-- stretches of one string the later one.  A string that says nothing has a tensor on every wire
-- it crosses, so there is no gap.
local G = require_tenkz 'geometry'
local Path = require_tenkz 'path'
local Weave = {}
local abs, max, min = math.abs, math.max, math.min
local GAP, CLOSE = .24, .3                         -- on either side; to an end that is not crossed

-- ---------------------------------------------------------------- which stretch
local function place(frame, c)
  local n = c.leg and c.tensor or c.node
  return n and { n.x, n.y } or frame:point(c.p)
end

-- how far the point p with the direction u is from the line from a to b
local function off(p, u, a, b)
  local v = { b[1] - a[1], b[2] - a[2] }
  local len = v[1] ^ 2 + v[2] ^ 2
  local t = len > 0 and max(0, min(1, ((p[1] - a[1]) * v[1] + (p[2] - a[2]) * v[2]) / len)) or 0
  local d = G.unit(v)
  return math.sqrt((a[1] + t * v[1] - p[1]) ^ 2 + (a[2] + t * v[2] - p[2]) ^ 2)
    + abs(d[1] * u[2] - d[2] * u[1])
end

-- the number of the stretch of a string that runs through p along u, and how it passes
local function stretch(frame, s, p, u)
  local best, least
  for i, c in ipairs(s.path) do
    local next = s.path[i + 1] or s.path.cyclic and s.path[1]
    local d = next and off(p, u, place(frame, c), place(frame, next))
    if d and (not least or d < least) then best, least = i, d end
  end
  return best, s.path[best].pass
end

-- ---------------------------------------------------------------- which one is below
local LEVEL = { over = 1, under = -1 }
-- of the strokes a and b at a crossing with the places x and y on them; nothing if they touch
local function below(net, a, x, b, y)
  local function rank(stroke, t)
    if not stroke.string then return nil end
    local s, path = net.strings[stroke.string], stroke.path
    local number, pass = stretch(net.frame, s, path:point(t), path:heading(t))
    return { LEVEL[pass] or 0, stroke.string, number }
  end
  local r, s = rank(a, x), rank(b, y)
  if not (r and s) then
    local level = (r or s)[1]
    if level == 0 then return nil end
    return (level > 0) == (r ~= nil) and 'second' or 'first'
  end
  for i = 1, 3 do if r[i] ~= s[i] then return r[i] < s[i] and 'first' or 'second' end end
end

-- ---------------------------------------------------------------- all strokes
-- Cuts the strokes; each gets  .parts , the paths that are left of it.
function Weave.cut(net, strokes)
  local cuts = {}
  for i, a in ipairs(strokes) do cuts[i] = {} end
  local function meet(i, k)
    local a, b = strokes[i], strokes[k]
    for _, c in ipairs(a.path:crossings(b.path, i == k)) do
      if a.path:is_inner(c[1], CLOSE) and b.path:is_inner(c[2], CLOSE) then
        local which = below(net, a, c[1], b, c[2])
        if which == 'first' then table.insert(cuts[i], c[1])
        elseif which == 'second' then table.insert(cuts[k], c[2]) end
      end
    end
  end
  for i, a in ipairs(strokes) do for k = 1, a.string and #strokes or 0 do
    if k <= i or not strokes[k].string then meet(i, k) end
  end end
  for i, a in ipairs(strokes) do a.parts = a.path:without(cuts[i], GAP) end
end

return Weave
