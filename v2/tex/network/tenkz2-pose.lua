-- tenkz2, poses: a type may have its legs in more than one way, and a tensor takes the one in which most of
-- them meet those of its neighbours.
--
--   node   .pose               the number of the one that it takes, if its type has any
--          .allowed            those that the cell leaves open, and while they are compared
--          .poses[pose]        its legs in each of them
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Ports = require_tenkz 'ports'
local Pose = {}
local EPS, place = Space.EPS, Space.place

local function legs_in_pose(n, pose)
  local legs = {}
  for _, p in ipairs(n.type.ports) do
    local word = n.time:word(p.alt[math.min(pose, #p.alt)])
    for _, l in ipairs(Space.face(n, p.name, Space.direction(word, n.V), p.count)) do
      l.word, l.arrow, l.sty, l.of_each = word, p.arrow, p.style, p.count == '*'
      legs[#legs + 1] = l
    end
  end
  return legs
end

-- The poses that a cell allows: the one of  pose=2 , or those with the most of the legs it names.
-- Two that are the same, as  out  and  right  may be, count once.
local function allowed_poses(n)
  if n.look.pose then return { n.look.pose } end
  local best, most, seen = {}, 0, {}
  for pose = 1, n.type.poses do
    local has, count, words = {}, 0, {}
    for i, l in ipairs(n.poses[pose]) do has[l.word], words[i] = true, l.word end
    local key = table.concat(words, ' ')
    for _, q in ipairs(n.asked) do
      if q.value ~= 'none' and has[S.leg(q.dir)] then count = count + 1 end
    end
    if count > most then best, most = {}, count end
    if count == most and not seen[key] then best[#best + 1], seen[key] = pose, true end
  end
  return best
end

-- what stands next to a leg and points at it:  { leg =, node =, pose = the one in which it has this leg }
local function partners(compass, l)
  local out = {}
  for _, c in ipairs(compass.facing(l)) do
    local t = Space.meets(l, c.leg)
    if t and t <= 1 + EPS then out[#out + 1] = c end
  end
  return out
end

-- how well a leg finds a partner; one that may still turn counts less, or not at all if this is to be sure
local function score(near, sure)
  local best = 0
  for _, c in ipairs(near) do
    local chosen = c.node.pose
    local fixed = chosen or not c.node.type
    local there = not c.pose or not chosen or chosen == c.pose
    if there and (fixed or not sure) then best = math.max(best, fixed and 1 or .9) end
  end
  return best
end

-- the best pose, the first one of equals, and how much better it is than all others
local function best_pose(near, n, sure)
  local best, most, second = nil, -1, -1
  for _, pose in ipairs(n.allowed) do
    local sum = 0
    for _, l in ipairs(n.poses[pose]) do sum = sum + score(near[l], sure) end
    if sum > most + EPS then best, most, second = pose, sum, most
    else second = math.max(second, sum) end
  end
  return best, most - second
end

-- Tensors for which those that have their pose already decide go first, so that the order in which
-- they are written does not matter; if there are none, the first one that is left.
local function decide(near, undecided)
  local found, left = false, {}
  for _, n in ipairs(undecided) do
    local pose, lead = best_pose(near, n, true)
    if lead > EPS then n.pose, found = pose, true else left[#left + 1] = n end
  end
  if #left == 0 then return end
  if not found then
    local n = table.remove(left, 1)
    n.pose = (best_pose(near, n))
  end
  return decide(near, left)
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
function Pose.may_reach(n, side, p)
  local function has(legs)
    for _, l in ipairs(legs) do if l.word == side and Space.same(place(l), p) then return true end end
    return false
  end
  if not n.type then return has(n.legs) end
  take_poses(n)
  for _, pose in ipairs(n.allowed) do if has(n.poses[pose]) then return true end end
  return false
end

-- Every tensor takes the pose in which most of its legs meet legs of its neighbours.
function Pose.choose(net)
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
  local near = {}                                  -- of every leg that somebody may have
  for _, n in ipairs(undecided) do for _, pose in ipairs(n.allowed) do
    for _, l in ipairs(n.poses[pose]) do near[l] = partners(compass, l) end
  end end
  decide(near, undecided)
  for _, n in ipairs(net.nodes) do if n.type then n.legs, n.poses = n.poses[n.pose], nil end end
end

return Pose
