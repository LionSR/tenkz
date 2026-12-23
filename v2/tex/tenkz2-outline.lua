-- tenkz2, outlines: the boundary of a set of sites, as polygons.
local Outline = {}
local floor = math.floor

-- The plane is cut into columns and rows: an even number 2i is the line i of the sites, an odd
-- one the gap behind it.  A gap belongs to the set if the lines on both of its sides do.
local function filled(covers, box)
  local w, h = box.hi[1] - box.lo[1], box.hi[2] - box.lo[2]
  local function full(i, j)
    if i < 0 or j < 0 or i > 2 * w or j > 2 * h then return false end
    for a = floor(i / 2), floor((i + 1) / 2) do for b = floor(j / 2), floor((j + 1) / 2) do
      if not covers(box.lo[1] + a, box.lo[2] + b) then return false end
    end end
    return true
  end
  return full, w, h
end

-- from every corner the edges that leave it, with the inside on the left
local function edges(full, w, h)
  local from = {}
  local function edge(a, b, c, d)
    local key = a .. ',' .. b
    from[key] = from[key] or {}
    table.insert(from[key], { c, d })
  end
  for i = 0, 2 * w do for j = 0, 2 * h do if full(i, j) then
    if not full(i, j - 1) then edge(i, j, i + 1, j) end
    if not full(i + 1, j) then edge(i + 1, j, i + 1, j + 1) end
    if not full(i, j + 1) then edge(i + 1, j + 1, i, j + 1) end
    if not full(i - 1, j) then edge(i, j + 1, i, j) end
  end end end
  return from
end

local function walk(from, i, j)
  local corners, p = {}, { i, j }
  repeat
    corners[#corners + 1] = p
    p = table.remove(from[p[1] .. ',' .. p[2]])
  until p[1] == i and p[2] == j
  return corners
end

-- the corners at which the boundary turns, on paper and moved outward by pad
local function on_paper(corners, X, Y, pad)
  local loop, n = {}, #corners
  for k = 1, n do
    local a, b, c = corners[(k - 2) % n + 1], corners[k], corners[k % n + 1]
    local ux, uy, vx, vy = b[1] - a[1], b[2] - a[2], c[1] - b[1], c[2] - b[2]
    if ux ~= vx or uy ~= vy then
      loop[#loop + 1] = { X(b[1]) + pad * (uy + vy), Y(b[2]) - pad * (ux + vx) }
    end
  end
  return loop
end

-- The closed polygons around the sites of a box for which  covers(x, y)  holds.  ex(k, side)
-- and ey(k, side) are the coordinates of the two sides, -1 and 1, of the line k.
function Outline.of(covers, box, ex, ey, pad)
  local full, w, h = filled(covers, box)
  local from, loops = edges(full, w, h), {}
  local function X(i) return ex(box.lo[1] + floor(i / 2), i % 2 == 0 and -1 or 1) end
  local function Y(j) return ey(box.lo[2] + floor(j / 2), j % 2 == 0 and -1 or 1) end
  for i = 0, 2 * w + 1 do for j = 0, 2 * h + 1 do
    local start = from[i .. ',' .. j]
    while start and #start > 0 do loops[#loops + 1] = on_paper(walk(from, i, j), X, Y, pad) end
  end end
  return loops
end

return Outline
