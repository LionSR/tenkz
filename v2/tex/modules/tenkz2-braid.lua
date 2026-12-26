-- tenkz2, braids: a product of operators on strands becomes rows, the first factor on top.
--
--   word     factors in the order of the product
--   factor   X_i              the operator X on the strands i, i+1, ...
--            X_i^n  (word)^n  a power; a negative one is that of the inverse
--
-- Letters: s a crossing, the line up to the right in front; t an exchange without a front;
-- e the product \cup\cap ; \cap_i and \cup_i begin and end two strands.  Any other letter is a
-- tensor; one that is not declared is a gate on two strands.  {P : wide=3}_1  is a cell in the
-- place of a letter.
--
-- A factor stands as high as those before it allow; every line of the text begins a new row.
--
--   factor   .cell .inverse            what it is, and what its inverse is
--            .first .last              its strands
--            .begins .ends             they begin or end here
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Language = require_tenkz 'language'
local Cell = require_tenkz 'cell'
local Number = require_tenkz 'number'

local LETTERS = {
  s = { cell = '\\times : over', inverse = '\\times : under', wide = 2 },
  t = { cell = '\\times', inverse = '\\times', wide = 2 },
  e = { cell = '\\asymp', wide = 2 },
  ['\\cap'] = { cell = '\\cap', begins = true, wide = 2 },
  ['\\cup'] = { cell = '\\cup', ends = true, wide = 2 },
}

local function letter_of(world, x)
  if LETTERS[x.name] then return LETTERS[x.name] end
  local parts = S.divide(S.unbrace(x.name), ':')
  local text, mods = S.trim(parts[1]), table.concat(parts, ',', 2)
  if x.sup then text = text .. '^{' .. x.sup .. '}' end
  local declared = W.named(world, '', text)
  local wide = Cell.said({ world = world, scope = '' }, { text = text, mods = S.options(mods) }).wide
    or declared and 1 or 2
  if not declared then mods = 'gate, wide=' .. wide .. ', ' .. mods end
  return { cell = text .. ' : ' .. mods, wide = wide, power = 1 }
end

local function factor(world, x)
  local letter, first = letter_of(world, x), tonumber(x.sub)
  if not first then S.fail('%s needs the number of a strand:  %s_1', x.name, x.name) end
  local n = letter.power or not x.sup and 1 or tonumber(x.sup)
  if not n then S.fail('%s is not a number, so it is no power of  %s', x.sup, x.name) end
  return { cell = letter.cell, inverse = letter.inverse, first = first, last = first + letter.wide - 1,
           begins = letter.begins, ends = letter.ends }, n
end

local function inverse(x)
  local out = setmetatable({ inverse = x.cell }, { __index = x })
  out.cell = x.inverse or S.fail('%s  has no inverse', x.cell)
  return out
end

-- the word n times, for a negative n its inverse
local function power(word, n)
  local out = {}
  for _ = 1, math.abs(n) do
    for k = 1, #word do out[#out + 1] = n < 0 and inverse(word[#word + 1 - k]) or word[k] end
  end
  return out
end

local function read_word(world, s)
  local out, i = {}, s:match '^%s*()'
  while i <= #s do
    local part, n
    if s:sub(i, i) == '(' then
      local x
      part, i = S.bracket(s, i)
      part = read_word(world, part)
      x, i = S.scripts(s, i)
      n = not x.sup and 1 or tonumber(x.sup) or S.fail('%s is not a number, so it is no power', x.sup)
    else
      part, i = S.with_scripts(s, i)
      part, n = factor(world, part)
      part = { part }
    end
    table.move(power(part, n), 1, #part * math.abs(n), #out + 1, out)
    i = s:match('^%s*()', i)
  end
  return out
end

-- ---------------------------------------------------------------- rows of cells
-- the factors of every row, each as high as it can stand
local function stack(words)
  local rows, floor = {}, 0
  for _, word in ipairs(words) do
    local depth = {}
    for _, x in ipairs(word) do
      local row = floor
      for j = x.first, x.last do row = math.max(row, depth[j] or 0) end
      for j = x.first, x.last do depth[j] = row + 1 end
      rows[row + 1] = rows[row + 1] or {}
      table.insert(rows[row + 1], x)
    end
    floor = #rows
  end
  return rows
end

-- the strands that are there above the first row: all but those that begin at a \cap
local function strands_above(rows, count)
  local there, met = {}, {}
  for j = 1, count do there[j] = true end
  for _, row in ipairs(rows) do for _, x in ipairs(row) do for j = x.first, x.last do
    if not met[j] then met[j], there[j] = true, not x.begins end
  end end end
  return there
end

local function cells(row, there, count)
  local out = {}
  for j = 1, count do out[j] = there[j] and '|' or '' end
  for _, x in ipairs(row) do
    for j = x.first, x.last do
      if there[j] == (x.begins or false) then
        S.fail('at  %s  the strand %d %s', x.cell, j, there[j] and 'is there already' or 'is not there')
      end
      out[j], there[j] = '', not x.ends
    end
    out[x.first] = x.cell
  end
  return table.concat(out, ' & ')
end

-- the first strand that  trace  closes:  trace  closes all,  trace=y_{2,3}  the second and the third of three
local function first_closed(trace, count)
  local axis, _, which = S.leg(trace == true and 'y' or trace)
  if not which then return 1 end
  local list = Number.values(which)
  table.sort(list)
  for i, k in ipairs(list) do
    if axis ~= 'y' or k ~= count - #list + i then
      S.fail('trace=%s:  only the last strands of a braid can be closed, like  trace=y_%d', trace, count)
    end
  end
  return list[1]
end

-- the strands from the first one on closed around the right side, one loop in the other
local function close(rows, first, count)
  local n = count - first + 1
  for i, row in ipairs(rows) do rows[i] = row .. (' & |'):rep(n) end
  local function turn(word)
    return ('| & '):rep(first - 1) .. word .. ' : wide=' .. 2 * n .. (' &'):rep(2 * n - 1)
  end
  table.insert(rows, 1, turn '\\cap')
  rows[#rows + 1] = turn '\\cup'
end

-- strands=4 , or their looks at the upper end:  strands={red,,blue}
local function looks(strands)
  local list = strands and not tonumber(strands) and S.divide(strands, ',') or {}
  return list, tonumber(strands) or #list
end

Language.reader('braid', 'strands trace time', function(lines, given, world)
  local words = {}
  if (given.time or 'down') ~= 'down' then S.fail('a braid is read downward, not  time=%s', given.time) end
  for i, line in ipairs(lines) do words[i] = read_word(world, line) end
  local rows, styles, count = stack(words), looks(given.strands)
  for _, row in ipairs(rows) do for _, x in ipairs(row) do count = math.max(count, x.last) end end
  local there, out = strands_above(rows, count), {}
  if #styles > 0 or #rows == 0 then
    for j = 1, count do out[j] = there[j] and '| : ' .. (styles[j] or '') or '' end
    out = { table.concat(out, ' & ') }
  end
  for _, row in ipairs(rows) do out[#out + 1] = cells(row, there, count) end
  if given.trace then close(out, first_closed(given.trace, count), count) end
  return out
end)
