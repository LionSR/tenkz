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
  n.legs = {}
  for _, p in ipairs(n.type.ports) do Ports.give(n, p, n.time:word(p.alt[math.min(pose, #p.alt)])) end
  return n.legs
end

-- The poses that a cell allows: the one of  pose=2 , or those with the most of the legs it names.
-- Two that are the same, as  out  and  right  may be, count once.
local function allowed_poses(n)
  if n.look.pose then
    return { n.poses[n.look.pose] and n.look.pose or S.fail('%s  has no pose  %g', n.text, n.look.pose) }
  end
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

-- Is it a line that goes along a row or along a column?  A matrix is one, and dots are, so a leg in front of
-- them meets what is behind them.
local function is_line(n)
  if n.dots then return true end
  if not n.type or n.type.poses == 1 or n.look.auto then return false end
  local along = {}
  for _, legs in ipairs(n.poses) do
    if #legs ~= 2 or not Space.same(legs[1].dir, Space.neg(legs[2].dir)) then return false end
    along[Space.axis(legs[1].dir) or 0] = true
  end
  return along[1] and along[n.V] or false
end

-- What stands next to a leg of a tensor and has one that meets it:
--   .node .leg
--   .pose      the one in which it has this leg
--   .certain   it has the leg in all its poses
--   .line      it is one
-- and  .blocked  if there is something that never has one.
local function partners(net, compass, l)
  local out, poses, foot = {}, {}, Space.add(Space.middle(l), l.dir)
  for _, c in ipairs(compass.facing(l)) do
    local t = Space.meets(l, c.leg)
    if t and t <= 1 + EPS then
      out[#out + 1] = { leg = c.leg, node = c.node, pose = c.pose, line = is_line(c.node) }
      poses[c.node] = (poses[c.node] or 0) + 1
    end
  end
  for _, c in ipairs(out) do c.certain = not c.pose or poses[c.node] >= #c.node.allowed end
  for _, n in ipairs(net.nodes) do if n ~= l.node and Space.covers(n, foot) then
    local takes = n.look.auto and not Ports.refused(n, Space.OPPOSITE[l.word])
    if takes then out[#out + 1] = { node = n } elseif not n.dots then out.blocked = #out == 0 end
  end end
  return out
end

-- How well a leg finds a partner, from 0 to 1.  One that may still turn counts less, or not at all if this
-- is to be  sure .  Behind a line that is undecided counts what stands at its end, and a little that it is
-- there, so that matrices alone stay in a row.  A leg had better not end in front of something else.
local MAY, LINK, BLOCKED = .9, .2, -.1
local function score(near, l, sure)
  local best = near[l].blocked and BLOCKED or 0
  for _, c in ipairs(near[l]) do
    local found = 0
    if c.certain and not c.line then found = 1
    elseif c.node.pose and c.pose then found = c.node.pose == c.pose and 1 or 0
    elseif c.line then
      found = sure and 0 or LINK
      for _, m in ipairs(c.pose and c.node.poses[c.pose] or c.node.legs) do
        if Space.same(m.dir, l.dir) then found = math.max(found, score(near, m, sure)) end
      end
    elseif not sure then found = MAY end
    best = math.max(best, found)
  end
  return best
end

-- the best pose, the first one of equals, and how much better it is than all others can be
local function best_pose(near, n, sure)
  local best, most, may, lead = nil, -math.huge, {}, math.huge
  local function sum(pose, certain)
    local out = 0
    for _, l in ipairs(n.poses[pose]) do out = out + score(near, l, certain) end
    return out
  end
  for _, pose in ipairs(n.allowed) do
    local least = sum(pose, sure)
    may[pose] = sure and sum(pose) or least
    if least > most + EPS then best, most = pose, least end
  end
  for _, pose in ipairs(n.allowed) do if pose ~= best then lead = math.min(lead, most - may[pose]) end end
  return best, lead
end

-- Tensors for which those that have their pose already decide go first; if there are none, the one for which
-- it is clearest.  So the order in which they are written does not matter.
local function decide(near, undecided)
  local found, left, clearest, best, most = {}, {}, nil, nil, -math.huge
  for _, n in ipairs(undecided) do
    local pose, lead = best_pose(near, n, true)
    if lead > EPS then found[n] = pose else left[#left + 1] = n end
  end
  for n, pose in pairs(found) do n.pose = pose end
  if #left == 0 then return end
  if #left == #undecided then
    for i, n in ipairs(left) do
      local pose, lead = best_pose(near, n)
      if lead > most + EPS then clearest, best, most = i, pose, lead end
    end
    table.remove(left, clearest).pose = best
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
  local function look(legs) for _, l in ipairs(legs) do near[l] = partners(net, compass, l) end end
  for _, n in ipairs(undecided) do for _, pose in ipairs(n.allowed) do look(n.poses[pose]) end end
  for _, n in ipairs(net.nodes) do if n.dots then look(n.legs) end end
  decide(near, undecided)
  for _, n in ipairs(net.nodes) do if n.type then n.legs, n.poses = n.poses[n.pose], nil end end
end

return Pose
