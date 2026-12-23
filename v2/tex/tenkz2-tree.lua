-- tenkz2, trees: brackets become lines that meet in vertices.
--
--   tree     x                  a line with the label x
--            (tree tree ...)_e  a vertex; e labels the line below it and ^\mu the vertex itself
--   text     tree               its lines are fused from above; root=above  turns it around
--            tree \to tree      they are fused, then split again:  (a b)_c \to (a' b')
--
-- {x : red}  is a line with options, in the place of a label.
--
--   node     .label .mark       of its line, of its vertex
--            .first .last       the leaves over which it stands
--            .x .y              where its vertex is, or the end of a leaf
--            [1] [2] ...        its branches; none for a leaf
--
-- The vertex below the leaves i to k stands at ((i+k)/2, -(k-i)/2) , so in every tree the lines to
-- the first and the last leaf have the same slope.
local S = require_tenkz 'syntax'
local Language = require_tenkz 'language'
local TRUNK = .7                                   -- the length of the line at the root

local function read_tree(s, i, count)
  if s:sub(i, i) ~= '(' then
    local from = i
    i = select(2, Language.symbol(s, i))
    return { label = S.unbrace(s:sub(from, i - 1)), first = count + 1, last = count + 1 }, i, count + 1
  end
  local out, inside, scripts = { first = count + 1 }, nil, nil
  inside, i = Language.bracket(s, i)
  local j = inside:match '^%s*()'
  while j <= #inside do
    out[#out + 1], j, count = read_tree(inside, j, count)
    j = inside:match('^%s*()', j)
  end
  if #out == 0 then S.fail('a vertex  ()  has no lines') end
  scripts, i = Language.scripts(s, i)
  out.last, out.label, out.mark = count, scripts.sub, scripts.sup
  return out, i, count
end

local function whole_tree(s)
  s = S.trim(s)
  local tree, i = read_tree(s, 1, 0)
  if s:find('%S', i) then S.fail('a tree is one bracket or one line; behind it stands  %s', s:sub(i)) end
  return tree
end

-- ---------------------------------------------------------------- places
-- Every node of a tree gets its place.  The leaves stand at the height y, the vertex of the root
-- half as far below them as they are wide; for a split tree it is the other way around.
local function place(tree, x, y, split)
  local half = (tree.last - tree.first) / 2
  local top = split and y - half or y
  local function put(node)
    local depth = (node.last - node.first) / 2
    node.x = x + (node.first + node.last - tree.first - tree.last) / 2
    node.y = split and top + depth or top - depth
    for _, b in ipairs(node) do put(b) end
  end
  put(tree)
  return y - half
end

-- ---------------------------------------------------------------- lines
-- A line through some points.  `text' is its label with options; it stands at the start or the
-- end, if that is open, else in the middle.
local function wire(text, points, open)
  local parts, at = S.divide(text or '', ':'), {}
  local label, options = S.trim(parts[1]), { table.unpack(parts, 2) }
  if open and label ~= '' then options[#options + 1], label = open .. '={' .. label .. '}', '' end
  if #points > 2 then options[#options + 1] = 'smooth' end
  for i, p in ipairs(points) do at[i] = ('(%g,%g)'):format(p.x, p.y) end
  return label .. ' \\wire ' .. table.concat(at, ', ') .. ' : ' .. table.concat(options, ',')
end

local function vertex(node, split)
  local look = node.mark and 'point, label=' .. (split and 'upright' or 'downright') or 'joint'
  return ('%s : %s \\at (%g,%g)'):format(node.mark or '', look, node.x, node.y)
end

-- The vertices of a tree and the lines between them.  The leaves are open ends, or  meet(leaf, node)
-- says what becomes of the line between a leaf and its vertex.
local function draw(out, node, split, meet)
  if #node > 0 then out[#out + 1] = vertex(node, split) end
  for _, b in ipairs(node) do
    draw(out, b, split, meet)
    if #b == 0 and meet then meet(b, node)
    elseif split then out[#out + 1] = wire(b.label, { node, b }, #b == 0 and 'end')
    else out[#out + 1] = wire(b.label, { b, node }, #b == 0 and 'start') end
  end
end

-- the lines from the leaves of a split tree to those of the next one, which is fused
local function join_leaves(out, trees, k)
  local T, U, above = trees[k], trees[k + 1], {}
  if T.last ~= U.last then S.fail('%d lines cannot go on as %d', T.last, U.last) end
  draw(out, T, true, function(leaf, node) above[leaf.first] = { leaf, node } end)
  draw(out, U, false, function(leaf, node)
    local upper, from = table.unpack(above[leaf.first])
    out[#out + 1] = wire(leaf.label or upper.label, { from, upper, node })
  end)
end

-- the line at the root, between two trees or with an open end
local function trunk(T, U, y)
  local root = T or U
  local above = T or { x = root.x, y = y }
  local below = U or { x = root.x, y = y }
  local open = not (T and #T > 0) and 'start' or not (U and #U > 0) and 'end' or nil
  return wire(T and T.label or U and U.label, { above, below }, open)
end

Language.reader('tree', 'root', function(lines, given)
  local out = {}
  for _, line in ipairs(lines) do
    local trees, y, split = S.split(line, '\\to'), 0, given.root == 'above'
    for k, text in ipairs(trees) do trees[k] = whole_tree(text) end
    local x = (trees[1].last + 1) / 2
    if split then
      out[1] = trunk(nil, place(trees[1], x, -TRUNK, true) and trees[1], 0)
      y = -TRUNK
    end
    for k, T in ipairs(trees) do
      local after = trees[k + 1]
      y = place(T, x, y, split)
      if split and after then
        place(after, x, y, false)
        join_leaves(out, trees, k)
      elseif split or k == 1 or not trees[k - 1] then draw(out, T, split) end
      if not split then
        y = y - TRUNK
        if after then place(after, x, y, true) end
        out[#out + 1] = trunk(T, after, y)
      end
      split = not split
    end
  end
  return out
end)
