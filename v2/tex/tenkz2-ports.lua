-- tenkz2, ports: the legs a type gives to a tensor, and what a cell says about its legs.
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local Spell = require_tenkz 'spell'
local Ports = {}
local EPS, place = Space.EPS, Space.place

function Ports.is_direction(word) return W.DIR[word] or W.DIAGONAL[word] or word:sub(1, 1) == '(' end
-- a direction by its word or as a vector
function Ports.vector(name, V)
  if W.DIR[name] then return W.DIR[name] end
  if name:match '^%a' and not W.DIAGONAL[name] then Spell.fail('direction', name, W.DIR, W.DIAGONAL) end
  return Space.site(W.DIAGONAL[name] or Number.point(name), V)
end

local function add(n, list, word)
  for _, l in ipairs(list) do
    l.word = word
    n.legs[#n.legs + 1] = l
  end
  return list
end

local function remove(n, word)
  for i = #n.legs, 1, -1 do if n.legs[i].word == word then table.remove(n.legs, i) end end
end

local function legs_with(n, word)
  local out = {}
  for _, l in ipairs(n.legs) do if l.word == word then out[#out + 1] = l end end
  return out
end

-- ---------------------------------------------------------------- what a cell says
-- the text of a leg;  >i  <i  /i  put an arrow or a stroke on it
function Ports.write(l, text)
  local mark, rest = text:match('^([<>/])%s*(.*)$')
  if mark then l.arrow, text = mark, rest end
  l.label = text ~= '' and text or nil
end

-- the legs of  up*3 , of  up*  with one for every column, or of  up*{1,4}  above the columns 1, 4
local function counted(n, word, count, port)
  local dir = Ports.vector(word, n.V)
  if count:sub(1, 1) ~= '{' then return Space.face(n, port, dir, tonumber(count) or '*') end
  local all, chosen = Space.face(n, port, dir, '*'), {}
  for i, k in ipairs(S.list(S.unbrace(count))) do
    chosen[i] = all[tonumber(k)] or S.fail('%s*%s: there is no column  %s', word, count, k)
    chosen[i].index = i
  end
  return chosen
end

-- With a style  up*{2}[red]  says how some legs look and leaves the others:  the legs at these places,
-- which are added if there are none.
local function styled(n, word, list, style)
  for i, l in ipairs(list) do
    local there = false
    for _, old in ipairs(legs_with(n, word)) do if old.at == l.at then list[i], there = old, true end end
    if not there then add(n, { l }, word) end
    list[i].sty = W.chain(list[i].sty, style)
  end
  return list
end

-- up=i names a leg, up adds one, up*3 makes it three, up=none removes it, and up=@x ties it
-- to the other @x .  A name  inside  stands in the tensor and says nothing about the wire.
function Ports.ask(n)
  for _, q in ipairs(n.asked) do
    local word, count = q.dir:match('^(.-)%s*%*%s*(.*)$')
    local found
    if word then
      local first = legs_with(n, word)[1]
      found = counted(n, word, count, first and first.port or word)
      if q.style then styled(n, word, found, q.style) else remove(n, word); add(n, found, word) end
    end
    word = word or q.dir
    if q.value == 'none' then remove(n, word)
    else
      found = found or legs_with(n, word)
      if #found == 0 then found = add(n, Space.face(n, word, Ports.vector(word, n.V), '*'), word) end
      for i, text in ipairs(S.list(q.value or '')) do
        local l = found[i]
        if l and q.inside then l.inner = text ~= '' and text or nil
        elseif l and text:sub(1, 1) == '@' then l.tie = text
        elseif l then Ports.write(l, text) end
      end
    end
  end
end

-- ---------------------------------------------------------------- poses
-- A tensor whose type allows several poses takes the one in which most legs find a
-- partner; the first pose wins a tie.
local function legs_in_pose(n, pose)
  local legs = {}
  for _, p in ipairs(n.type.ports) do
    local word = n.time:word(p.alt[math.min(pose, #p.alt)])
    for _, l in ipairs(Space.face(n, p.name, Ports.vector(word, n.V), p.count)) do
      l.word, l.arrow = word, p.arrow
      legs[#legs + 1] = l
    end
  end
  return legs
end

-- The poses that a cell allows: the one of  pose=2 , or those with the most of the legs it names.
-- Two that are the same, as  out  and  right  may be, count once.
local function allowed_poses(n)
  if n.look.pose then return { tonumber(n.look.pose) } end
  local best, most, seen = {}, 0, {}
  for pose = 1, n.type.poses do
    local has, count, words = {}, 0, {}
    for i, l in ipairs(n.poses[pose]) do has[l.word], words[i] = true, l.word end
    local key = table.concat(words, ' ')
    for _, q in ipairs(n.asked) do
      if q.value ~= 'none' and has[q.dir:match '^[^*]*'] then count = count + 1 end
    end
    if count > most then best, most = {}, count end
    if count == most and not seen[key] then best[#best + 1], seen[key] = pose, true end
  end
  return best
end

-- how well a leg finds a partner next to it; a partner that may still turn counts less, or not
-- at all if this is to be sure
local function score(compass, l, sure)
  local best = 0
  for _, c in ipairs(compass.facing(l)) do
    local other = c.node
    if not c.pose or not other.pose or other.pose == c.pose then
      local t = Space.meets(l, c.leg)
      local fixed = other.pose or not other.type
      if t and t <= 1 + EPS and (fixed or not sure) then best = math.max(best, fixed and 1 or .9) end
    end
  end
  return best
end

-- the best pose, the first one of equals, and how much better it is than all others
local function best_pose(compass, n, sure)
  local best, most, second = nil, -1, -1
  for _, pose in ipairs(n.allowed) do
    local sum = 0
    for _, l in ipairs(n.poses[pose]) do sum = sum + score(compass, l, sure) end
    if sum > most + EPS then best, most, second = pose, sum, most
    else second = math.max(second, sum) end
  end
  return best, most - second
end

-- Tensors for which those that have their pose already decide go first, so that the order in which
-- they are written does not matter; if there are none, the first one that is left.
local function decide(compass, undecided)
  local found, left = false, {}
  for _, n in ipairs(undecided) do
    local pose, lead = best_pose(compass, n, true)
    if lead > EPS then n.pose, found = pose, true else left[#left + 1] = n end
  end
  if #left == 0 then return end
  if not found then
    local n = table.remove(left, 1)
    n.pose = (best_pose(compass, n))
  end
  return decide(compass, left)
end

-- the poses with all legs, those of the type and what the cell says about them
local function take_poses(n)
  n.poses = {}
  for pose = 1, n.type.poses do n.poses[pose] = legs_in_pose(n, pose) end
  n.allowed = allowed_poses(n)
  for _, pose in ipairs(n.allowed) do
    n.legs = n.poses[pose]
    Ports.ask(n)
  end
  n.legs = {}                                      -- until a pose is chosen
end

-- can a tensor have a leg to this side at the site p?
function Ports.may_reach(n, side, p)
  local function has(legs)
    for _, l in ipairs(legs) do if l.word == side and Space.same(place(l), p) then return true end end
    return false
  end
  if not n.type then return has(n.legs) end
  take_poses(n)
  for _, pose in ipairs(n.allowed) do if has(n.poses[pose]) then return true end end
  return false
end

function Ports.choose(net)
  local undecided, compass = {}, Space.compass()
  local function show(n, legs, pose)
    for _, l in ipairs(legs) do compass.add(l, { leg = l, node = n, pose = pose }) end
  end
  for _, n in ipairs(net.nodes) do
    if n.type then
      take_poses(n)
      if #n.allowed == 1 then n.pose = n.allowed[1] else undecided[#undecided + 1] = n end
      for _, pose in ipairs(n.allowed) do show(n, n.poses[pose], pose) end
    else show(n, n.legs) end
  end
  decide(compass, undecided)
  for _, n in ipairs(net.nodes) do if n.type then n.legs, n.poses = n.poses[n.pose], nil end end
end

-- ---------------------------------------------------------------- blocks
-- A block has a leg wherever a neighbour points at it.
local WORD = {
  { [-1] = 'left', [1] = 'right' }, { [-1] = 'front', [1] = 'back' }, { [-1] = 'down', [1] = 'up' },
}

-- a side of a union is where it is outermost
local function trim(b)
  for i = #b.legs, 1, -1 do
    if not Space.covers(b, place(b.legs[i])) then table.remove(b.legs, i) end
  end
end

local function answered(b, foot, a, sign)
  for _, l in ipairs(b.legs) do
    if l.dir[a] * sign < 0 and Space.same(place(l), foot) then return true end
  end
  return false
end

local function answer(net, b)
  local new = {}
  for _, n in ipairs(net.nodes) do if n ~= b then for _, l in ipairs(n.legs) do
    local a = Space.axis(l.dir)
    if a then
      local sign = l.dir[a] > 0 and 1 or -1
      local foot = Space.middle(l)
      foot[a] = foot[a] + sign
      if Space.covers(b, foot) and not answered(b, foot, a, sign) then
        new[#new + 1] = Space.leg(b, '', 1, Space.neg(l.dir), foot)
        new[#new].word = WORD[a][-sign]
      end
    end
  end end end
  for _, l in ipairs(new) do b.legs[#b.legs + 1] = l end
end

-- the legs of a side are numbered from left to right and from top to bottom
local function number(b)
  local V, count = b.V, {}
  table.sort(b.legs, function(l, m)
    if l.word ~= m.word then return l.word < m.word end
    local p, q = place(l), place(m)
    return Space.precedes({ p[1], -p[V] }, { q[1], -q[V] })
  end)
  for _, l in ipairs(b.legs) do
    count[l.word] = (count[l.word] or 0) + 1
    l.port, l.index = l.word, count[l.word]
  end
end

-- An open leg that ends in front of a tensor without a leg there looks like a wire between them:
-- a warning about the first one.
function Ports.unanswered(net)
  for _, l in ipairs(net.open) do
    local a = Space.axis(l.dir)
    local foot = Space.middle(l)
    if a and not l.outer and not l.hidden then
      foot[a] = foot[a] + l.dir[a]
      for _, b in ipairs(net.nodes) do
        local solid = b ~= l.node and b.type and not b.floating and b.look.shape ~= 'joint'
        if solid and Space.covers(b, foot) then
          return ('the leg  %s  of  %s  ends in front of  %s , which has no leg there')
            :format(l.word or '', l.node.text or '', b.text or '')
        end
      end
    end
  end
end

function Ports.touch(net)
  local blocks = {}
  for _, n in ipairs(net.nodes) do if n.look.auto then blocks[#blocks + 1] = n end end
  for _, b in ipairs(blocks) do
    if b.boxes and #b.boxes > 1 then trim(b) end
    answer(net, b)
    number(b)
  end
end

return Ports
