-- tenkz2, arrange: places for the vertices of a graph that has none.
--
-- Two vertices should be as far apart on paper as they are along the edges.  The places that come next to
-- this are found by majorization (Gansner, Koren, North 2004); then the picture is turned until its edges
-- run along the axes, and put on whole sites if it nearly lies on them, as a chain or a grid does.
--
--   graph   .n   and a list of edges { v, w }
--   places  [v] = { x, y }
local Arrange = {}

-- ---------------------------------------------------------------- distances along the edges
local function neighbours(graph)
  local near = {}
  for v = 1, graph.n do near[v] = {} end
  for _, e in ipairs(graph) do if e[1] ~= e[2] then
    table.insert(near[e[1]], e[2])
    table.insert(near[e[2]], e[1])
  end end
  return near
end

-- from v to all vertices that it is connected to, and these in the order of the distance
local function distances(near, v)
  local far, order = { [v] = 0 }, { v }
  for _, x in ipairs(order) do for _, y in ipairs(near[x]) do
    if not far[y] then far[y], order[#order + 1] = far[x] + 1, y end
  end end
  return far, order
end

-- ---------------------------------------------------------------- places by distances
-- The longest direction of points of which only the distances are known: the first eigenvector of  gram ,
-- times the root of its value.
local function longest(gram, n)
  local x, value = {}, 0
  for i = 1, n do x[i] = math.sin(i * 1.7) + i / n end
  for _ = 1, 100 do
    local y, sum = {}, 0
    for i = 1, n do
      y[i] = 0
      for k = 1, n do y[i] = y[i] + gram[i][k] * x[k] end
      sum = sum + y[i] ^ 2
    end
    value = math.sqrt(sum)
    if value < 1e-9 then break end
    for i = 1, n do x[i] = y[i] / value end
  end
  for i = 1, n do x[i] = x[i] * math.sqrt(value) end
  return x
end

-- a beginning by classical scaling, exact for a chain
local function begin(list, far)
  local n, gram, mean, all, axes = #list, {}, {}, 0, {}
  for i, v in ipairs(list) do
    mean[i] = 0
    for _, w in ipairs(list) do mean[i] = mean[i] + far[v][w] ^ 2 / n end
    all = all + mean[i] / n
  end
  for i, v in ipairs(list) do
    gram[i] = {}
    for k, w in ipairs(list) do gram[i][k] = (mean[i] + mean[k] - all - far[v][w] ^ 2) / 2 end
  end
  for a = 1, 2 do
    local x = longest(gram, n)
    local norm = 0
    for i = 1, n do norm = norm + x[i] ^ 2 end
    for i = 1, n do for k = 1, n do gram[i][k] = gram[i][k] - (norm > 1e-9 and x[i] * x[k] or 0) end end
    axes[a] = x
  end
  local places = {}
  for i, v in ipairs(list) do places[v] = { axes[1][i], axes[2][i] } end
  return places
end

local ROUNDS = 300
local function majorize(list, far, places)
  for _ = 1, ROUNDS do
    local moved = 0
    for _, v in ipairs(list) do
      local p, x, y, sum = places[v], 0, 0, 0
      for _, w in ipairs(list) do if w ~= v then
        local q, d = places[w], far[v][w]
        local dx, dy = p[1] - q[1], p[2] - q[2]
        local length = math.max(math.sqrt(dx * dx + dy * dy), 1e-6)
        local weight = 1 / (d * d)
        x, y, sum = x + weight * (q[1] + d * dx / length), y + weight * (q[2] + d * dy / length), sum + weight
      end end
      if sum > 0 then
        moved = math.max(moved, math.abs(x / sum - p[1]), math.abs(y / sum - p[2]))
        p[1], p[2] = x / sum, y / sum
      end
    end
    if moved < 1e-4 then return end
  end
end

-- ---------------------------------------------------------------- turning and rounding
-- see(x, y)  for every edge of a part, as the vector from one end to the other
local function each_edge(list, places, graph, see)
  local inside = {}
  for _, v in ipairs(list) do inside[v] = true end
  for _, e in ipairs(graph) do if inside[e[1]] and e[1] ~= e[2] then
    local p, q = places[e[1]], places[e[2]]
    see(q[1] - p[1], q[2] - p[2])
  end end
end

-- edges along the axes, rather wide than high, and the first vertex on the left
local function turn(list, places, graph)
  local re, im = 0, 0
  each_edge(list, places, graph, function(dx, dy)
    local angle = 4 * math.atan(dy, dx)
    re, im = re + math.cos(angle), im + math.sin(angle)
  end)
  local angle, x, y, xx, yy = -math.atan(im, re) / 4, 0, 0, 0, 0
  local function rotate(a)
    for _, v in ipairs(list) do
      local p = places[v]
      p[1], p[2] = math.cos(a) * p[1] - math.sin(a) * p[2], math.sin(a) * p[1] + math.cos(a) * p[2]
    end
  end
  rotate(angle)
  for _, v in ipairs(list) do x, y = x + places[v][1] / #list, y + places[v][2] / #list end
  for _, v in ipairs(list) do xx, yy = xx + (places[v][1] - x) ^ 2, yy + (places[v][2] - y) ^ 2 end
  if yy > xx + 1e-3 then rotate(math.pi / 2) end
  local first, last = places[list[1]], places[list[#list]]
  if first[1] > last[1] + .1 then for _, v in ipairs(list) do places[v][1] = -places[v][1] end end
  if first[2] < last[2] - .1 then for _, v in ipairs(list) do places[v][2] = -places[v][2] end end
end

-- an edge has the length one on the average
local function scale(list, places, graph)
  local sum, count = 0, 0
  each_edge(list, places, graph, function(dx, dy)
    sum, count = sum + math.sqrt(dx ^ 2 + dy ^ 2), count + 1
  end)
  for _, v in ipairs(list) do
    local p = places[v]
    p[1], p[2] = p[1] * count / math.max(sum, 1e-9), p[2] * count / math.max(sum, 1e-9)
  end
end

local NEAR = .3
local function round(list, places)
  local x, y, taken, whole = places[list[1]][1], places[list[1]][2], {}, {}
  for _, v in ipairs(list) do
    local p = places[v]
    local a, b = math.floor(p[1] - x + .5), math.floor(p[2] - y + .5)
    if taken[a .. ' ' .. b] or math.abs(p[1] - x - a) > NEAR or math.abs(p[2] - y - b) > NEAR then return end
    taken[a .. ' ' .. b], whole[v] = true, { a, b }
  end
  for v, p in pairs(whole) do places[v] = p end
end

-- ---------------------------------------------------------------- all together
-- the connected parts stand side by side
function Arrange.places(graph)
  local near, places, done, right = neighbours(graph), {}, {}, 0
  for first = 1, graph.n do if not done[first] then
    local far, _, list = {}, distances(near, first)
    table.sort(list)
    for _, v in ipairs(list) do done[v], far[v] = true, distances(near, v) end
    local part = begin(list, far)
    majorize(list, far, part)
    turn(list, part, graph)
    if #list > 1 then scale(list, part, graph) end
    round(list, part)
    local left, high, wide = math.huge, -math.huge, 0
    for _, v in ipairs(list) do left, high = math.min(left, part[v][1]), math.max(high, part[v][2]) end
    for _, v in ipairs(list) do
      local p = part[v]
      places[v] = { p[1] - left + right + 1, p[2] - high }
      wide = math.max(wide, p[1] - left)
    end
    right = right + wide + 1
  end end
  return places
end

return Arrange
