-- tenkz2, spelling: what somebody may have meant by a word that nobody knows.
local S = require_tenkz 'syntax'
local Spell = {}

-- how many letters must be changed, left out, added, or exchanged with their neighbour
local function distance(a, b)
  local rows = { [0] = {} }
  for j = 0, #b do rows[0][j] = j end
  for i = 1, #a do
    rows[i] = { [0] = i }
    for j = 1, #b do
      local same = a:byte(i) == b:byte(j)
      local d = math.min(rows[i - 1][j] + 1, rows[i][j - 1] + 1, rows[i - 1][j - 1] + (same and 0 or 1))
      local swapped = i > 1 and j > 1 and a:byte(i) == b:byte(j - 1) and a:byte(i - 1) == b:byte(j)
      if swapped then d = math.min(d, rows[i - 2][j - 2] + 1) end
      rows[i][j] = d
    end
  end
  return rows[#a][#b]
end

-- the known word most like this one; each list has the words it knows as keys
function Spell.nearest(word, lists)
  local best, least = nil, math.max(1, #word // 3) + 1
  for _, list in ipairs(lists) do for known in pairs(list) do
    local d = known == '' and math.huge or distance(word, known)
    if d < least or d == least and best and known < best then best, least = known, d end
  end end
  return best
end

-- fail because there is no  what  with this name
function Spell.fail(what, word, ...)
  local near = Spell.nearest(word, { ... })
  S.fail('there is no %s  %s%s', what, word, near and ' , but there is  ' .. near or '')
end

return Spell
