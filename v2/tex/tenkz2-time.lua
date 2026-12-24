-- tenkz2, time: which way a picture is read.
--
-- A type may call its sides  in  and  out :  out  is where time goes, so one declaration serves
-- circuits that run to the right, upward, downward and to the left.
--
--   time   .axis .sign      the axis along which time runs, and whether it runs up that axis
--          .across .next    the axis of the wires side by side, and the way to the next one
--          .sides           { in = 'down', out = 'up' }
--          .wire            the cell that lets a wire pass
local S = require_tenkz 'syntax'
local Time = {}
Time.__index = Time

local BACK = { right = 'left', left = 'right', up = 'down', down = 'up' }
local ABOVE = { up = 'back', down = 'front' }      -- seen from above, up on paper is back

-- the time of a picture in which it runs  right ,  left ,  up  or  down
function Time.new(way, V)
  if not BACK[way] then S.fail('time=%s: time runs  right ,  left ,  up  or  down', way) end
  local level = way == 'right' or way == 'left'
  local out, back = way, BACK[way]
  if V == 2 then out, back = ABOVE[out] or out, ABOVE[back] or back end
  return setmetatable({
    axis = level and 1 or V, sign = (way == 'right' or way == 'up') and 1 or -1,
    across = level and V or 1, next = level and -1 or 1,
    sides = { ['in'] = back, out = out }, wire = level and '-' or '|',
  }, Time)
end

-- the direction that is meant by  in  or  out ; every other word, and what follows it, stays
function Time:word(key) return (key:gsub('^%a+', self.sides)) end

return Time
