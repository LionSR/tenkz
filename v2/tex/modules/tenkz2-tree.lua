-- tenkz2, trees: brackets become lines that meet in vertices.
--
--   tree     x                  a line with the label x
--            (tree tree ...)_e  a vertex; e labels the line below it and ^\mu the vertex itself
--   text     tree               its lines are fused, downward or along  time=right|left|up
--            tree \to tree      they are fused, then split:  (a b)_c \to (a' b')
--            c \to tree         the line c is split
--
-- {x : red}  is a line with options, in the place of a label.
--
--   node     .label .mark       of its line, of its vertex
--            .first .last       the leaves over which it stands
--            .x .y              where its vertex is, or the end of a leaf
--            [1] [2] ...        its branches; none for a leaf
--
-- The vertex below the leaves i to k stands at ((i+k)/2, -(k-i)/2) , so in every tree the lines to
-- the first and the last leaf have the same slope.  All is computed for time that runs downward
-- and turned when it is written.
local S = require_tenkz 'syntax'
local Language = require_tenkz 'language'
local TRUNK, BETWEEN = .7, 1                       -- the line at the root, and between names of vertices

local function read_tree(s, i, count)
  if s:sub(i, i) ~= '(' then
    local from = i
    i = select(2, S.with_scripts(s, i))
    return { label = S.unbrace(s:sub(from, i - 1)), first = count + 1, last = count + 1 }, i, count + 1
  end
  local out, inside, scripts = { first = count + 1 }, nil, nil
  inside, i = S.bracket(s, i)
  local j = inside:match '^%s*()'
  while j <= #inside do
    out[#out + 1], j, count = read_tree(inside, j, count)
    j = inside:match('^%s*()', j)
  end
  if #out == 0 then S.fail('a vertex  ()  has no lines') end
  scripts, i = S.scripts(s, i)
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
-- how a place is turned for time in another direction, and the sides: along time, against it, that of
-- the names of vertices, the other one
local TURN = {
  down = { place = function(x, y) return x, y end, 'down', 'up', 'right', 'left' },
  up = { place = function(x, y) return x, -y end, 'up', 'down', 'right', 'left' },
  right = { place = function(x, y) return -y, -x end, 'right', 'left', 'down', 'up' },
  left = { place = function(x, y) return y, -x end, 'left', 'right', 'down', 'up' },
}

-- the text of a tree for one direction of time
local Text = {}
Text.__index = Text

local function text_for(time)
  local turn = TURN[time] or S.fail('time=%s: time runs  right ,  left ,  up  or  down', time)
  return setmetatable({ turn = turn }, Text)
end

function Text:place(node) return ('(%g,%g)'):format(self.turn.place(node.x, node.y)) end

-- beside the vertex, away from its lines: on the side from which the line to the next vertex leans away
function Text:side(node, split, to)
  local along, beside = self.turn[split and 2 or 1], self.turn[to and to.x > node.x and 4 or 3]
  local upright = along == 'up' or along == 'down'
  return upright and along .. beside or beside .. along
end

-- A line through some points.  `text' is its label with options; it stands at the start or the
-- end, if that is open, else in the middle.
function Text:wire(text, points, open)
  local parts, at = S.divide(text or '', ':'), {}
  local label, options = S.trim(parts[1]), { table.unpack(parts, 2) }
  if open and label ~= '' then options[#options + 1], label = open .. '={' .. label .. '}', '' end
  if #points > 2 then options[#options + 1] = 'smooth' end
  for i, p in ipairs(points) do at[i] = self:place(p) end
  self[#self + 1] = label .. ' \\wire ' .. table.concat(at, ', ') .. ' : ' .. table.concat(options, ',')
end

function Text:vertex(node, split, to)
  local look = node.mark and 'point, label=' .. self:side(node, split, to) or 'joint'
  self[#self + 1] = ('%s : %s \\at %s'):format(node.mark or '', look, self:place(node))
end

-- The vertices of a tree and the lines between them.  The leaves are open ends, or  meet(leaf, node)
-- says what becomes of the line between a leaf and its vertex.  A tree within another one hangs at its
-- vertex  to .
function Text:draw(node, split, meet, to)
  if #node > 0 then self:vertex(node, split, to) end
  for _, b in ipairs(node) do
    self:draw(b, split, meet, node)
    if #b == 0 and meet then meet(b, node)
    elseif split then self:wire(b.label, { node, b }, #b == 0 and 'end')
    else self:wire(b.label, { b, node }, #b == 0 and 'start') end
  end
end

-- the lines from the leaves of a split tree to those of the next one, which is fused
function Text:join_leaves(T, U)
  local above = {}
  if T.last ~= U.last then S.fail('%d lines cannot go on as %d', T.last, U.last) end
  self:draw(T, true, function(leaf, node) above[leaf.first] = { leaf, node } end)
  self:draw(U, false, function(leaf, node)
    local upper, from = table.unpack(above[leaf.first])
    self:wire(leaf.label or upper.label, { from, upper, node })
  end)
end

-- the line at the root, between two trees or with an open end
function Text:trunk(T, U, y)
  local root = T or U
  local above = T or { x = root.x, y = y }
  local below = U or { x = root.x, y = y }
  local open = not (T and #T > 0) and 'start' or not (U and #U > 0) and 'end' or nil
  local label = T and T.label or U and U.label
  if label and not open and T.mark and U.mark then label = label .. ':' .. self.turn[4] end
  self:wire(label, { above, below }, open)
end

-- trees that are fused and split in turn; the first one is fused
function Text:chain(trees)
  local x, y, split = (trees[1].last + 1) / 2, 0, false
  for k, T in ipairs(trees) do
    local after = trees[k + 1]
    y = place(T, x, y, split)
    if split and after then
      place(after, x, y, false)
      self:join_leaves(T, after)
    elseif split or k == 1 then self:draw(T, split) end
    if not split then
      y = y - (T.mark and after and after.mark and BETWEEN or TRUNK)
      if after then place(after, x, y, true) end
      self:trunk(T, after, y)
    end
    split = not split
  end
end

Language.reader('tree', 'time', function(lines, given)
  local text = text_for(given.time or 'down')
  for _, line in ipairs(lines) do
    local trees = S.split(line, '\\to')
    for k, tree in ipairs(trees) do trees[k] = whole_tree(tree) end
    text:chain(trees)
  end
  return text
end)
