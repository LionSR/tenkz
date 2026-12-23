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

-- the legs of  up*3 , of  up*  with one for every column, or of  up*{1,4}  below the columns 1, 4
local function counted(n, word, count)
  local dir = Ports.vector(word, n.V)
  if count:sub(1, 1) ~= '{' then return Space.face(n, word, dir, tonumber(count) or '*') end
  local all, chosen = Space.face(n, word, dir, '*'), {}
  for i, k in ipairs(S.list(S.unbrace(count))) do
    chosen[i] = all[tonumber(k)] or S.fail('%s*%s: there is no column  %s', word, count, k)
    chosen[i].index = i
  end
  return chosen
end

-- up=i names a leg, up adds one, up*3 makes it three, up=none removes it, and up=@x ties it
-- to the other @x
function Ports.ask(n)
  for _, q in ipairs(n.asked) do
    local word, count = q.dir:match('^(.-)%s*%*%s*(.*)$')
    if word then
      q.dir = word
      remove(n, word)
      add(n, counted(n, word, count), word)
    end
    if q.value == 'none' then remove(n, q.dir)
    else
      local found = legs_with(n, q.dir)
      if #found == 0 then found = add(n, Space.face(n, q.dir, Ports.vector(q.dir, n.V), '*'), q.dir) end
      for i, text in ipairs(S.list(q.value or '')) do
        local l = found[i]
        if l and text:sub(1, 1) == '@' then l.tie = text elseif l then Ports.write(l, text) end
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
    local word = p.alt[math.min(pose, #p.alt)]
    for _, l in ipairs(Space.face(n, p.name, Ports.vector(word, n.V), p.count)) do
      l.word, l.arrow = word, p.arrow
      legs[#legs + 1] = l
    end
  end
  return legs
end

-- the poses that a cell allows: the one of  pose=2 , or those with the most of the legs it names
local function allowed_poses(n)
  if n.look.pose then return { tonumber(n.look.pose) } end
  local best, most = {}, 0
  for pose = 1, n.type.poses do
    local has, count = {}, 0
    for _, l in ipairs(n.poses[pose]) do has[l.word] = true end
    for _, q in ipairs(n.asked) do
      if q.value ~= 'none' and has[q.dir:match '^[^*]*'] then count = count + 1 end
    end
    if count > most then best, most = {}, count end
    if count == most then best[#best + 1] = pose end
  end
  return best
end

-- how well a leg finds a partner next to it; a partner that may still turn counts less
local function score(compass, l)
  local best = 0
  for _, c in ipairs(compass.facing(l)) do
    local other = c.node
    if not c.pose or not other.pose or other.pose == c.pose then
      local t = Space.meets(l, c.leg)
      if t and t <= 1 + EPS then best = math.max(best, (other.pose or not other.type) and 1 or .9) end
    end
  end
  return best
end

local function best_pose(compass, n)
  local best, most = n.allowed[1], 0
  for _, pose in ipairs(n.allowed) do
    local sum = 0
    for _, l in ipairs(n.poses[pose]) do sum = sum + score(compass, l) end
    if sum > most + EPS then best, most = pose, sum end
  end
  return best
end

function Ports.choose(net)
  local undecided, compass = {}, Space.compass()
  local function show(n, legs, pose)
    for _, l in ipairs(legs) do compass.add(l, { leg = l, node = n, pose = pose }) end
  end
  for _, n in ipairs(net.nodes) do
    if n.type then
      n.poses = {}
      for pose = 1, n.type.poses do n.poses[pose] = legs_in_pose(n, pose) end
      n.allowed = allowed_poses(n)
      if #n.allowed == 1 then n.pose = n.allowed[1] else undecided[#undecided + 1] = n end
      for _, pose in ipairs(n.allowed) do show(n, n.poses[pose], pose) end
    else show(n, n.legs) end
  end
  for _, n in ipairs(undecided) do n.pose = best_pose(compass, n) end
  for _, n in ipairs(net.nodes) do if n.type then
    n.legs, n.poses = n.poses[n.pose], nil
    Ports.ask(n)
  end end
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
