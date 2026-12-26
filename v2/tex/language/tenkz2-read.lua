-- tenkz2, reading: the body of a picture becomes a list of cells and lines.
--
--   cell   .text .mods               the label, and options in the order they were written
--          .row .col .bracket        of the matrix; the bracket [ ... ] or \{ ... \} it closes
--          .grain                    \coarse{2}  its lattice, see space
--          .free                     a line of its own, with one of these:
--          .site                       \at    a point
--          .area                       \on    ranges { a, b } of references
--          .corners                    \face  ranges too: the corners of a rectangle
--          .on                         \at    the reference of a wire
--          .rim                        \at    a side:  down  or  down_3 , { side =, which = }
--          .hangs                      in a copy: a cell of a row, so that it reaches down from its place
--   cells  .rows .cols                 the size of the matrix, and all cells in order
--          .caps                       those with a  .rim
--
-- A reference is a point or the name of something:  { 1, 2 } , 'A' , 'A.right' , 'A--B' .
local S = require_tenkz 'syntax'
local Number = require_tenkz 'number'
local W = require_tenkz 'world'
local Space = require_tenkz 'space'
local Copy = require_tenkz 'copy'
local Read = {}

-- ---------------------------------------------------------------- definitions
-- \tndefine{\row}[2]{...}  gives a piece of a picture a name.  Where the name stands the piece is put in
-- before anything else is read; only  \row{i}{j} \at (0,3)  is a line of its own, see copy.  Options behind
-- the name,  \row{i}{j} : red , go to everything in it, behind what is written there.
local function definition_at(words, s, i)
  local t, j = S.token(s, i)
  local def = words[t]
  if not def then return nil end
  local args = {}
  for k = 1, def.count do
    j = s:match('^%s*()', j)
    if j > #s then S.fail('%s needs %d arguments', t, def.count) end
    local arg, next_one = S.token(s, j)
    args[k], j = S.unbrace(arg), next_one
  end
  return S.fill(def.body, args), j
end

-- \coarse{2}  before a line:  its places are blocks of 2 sites, in a plane of 2 by 2;
-- \coarse{2x1}  says how many columns and rows
local function coarse_line(line)
  local word, i = S.token(line, line:match '^%s*()')
  if word ~= '\\coarse' then return line end
  local grain, j = S.token(line, line:match('^%s*()', i))
  return line:sub(j), S.unbrace(grain)
end

-- does this line put copies of what a word stands for at some places?
local function is_copy(words, line)
  line = coarse_line(line)
  local text, i = definition_at(words, line, line:match '^%s*()')
  while text and i <= #line do
    local t, j = S.token(line, i)
    if t == '\\at' or t == '\\for' then return true elseif t == '&' then return false end
    i = j
  end
  return false
end

-- where the options of a cell or a line can stand:  T \at p  |  \for x=1..3
local function end_of_options(s)
  local i = 1
  while i <= #s do
    local t, j = S.token(s, i)
    if t == '\\for' or t == '\\where' then return i - 1 end
    i = j
  end
  return #s
end

local function with_options(text, options)
  if options == '' then return text end
  local lines = S.split(text, '\\\\')
  for i, line in ipairs(lines) do
    local cells = S.split(line, '&')
    for k, c in ipairs(cells) do if c:find '%S' then
      local last = end_of_options(c)
      cells[k] = c:sub(1, last) .. ' : ' .. options .. ' ' .. c:sub(last + 1)
    end end
    lines[i] = table.concat(cells, '&')
  end
  return table.concat(lines, '\\\\')
end

-- the options that stand behind a name at i, and where they end
local function options_behind(s, i)
  local from, last = s:match('^%s*:()', i), i
  if not from then return '', i end
  while last <= #s do
    local t, j = S.token(s, last)
    if t == '&' then break end
    last = j
  end
  return S.trim(s:sub(from, last - 1)), last
end

local put_in
local function put_in_line(words, s, level)
  local out, i, found = {}, 1, false
  while i <= #s do
    local text, j = definition_at(words, s, i)
    if text then
      local options
      found, options, j = true, options_behind(s, j)
      text = with_options(text, options)
    else
      text, j = S.token(s, i)
      if text:sub(1, 1) == '{' then text = '{' .. put_in(words, text:sub(2, -2), level) .. '}'
      else text = s:sub(i, j - 1) end
    end
    out[#out + 1] = text
    i = j
  end
  s = table.concat(out)
  return found and put_in(words, s, level + 1) or s
end

function put_in(words, s, level)
  if level > 50 then S.fail('a definition uses itself:  %s', s) end
  if not next(words) then return s end
  local lines = S.split(s, '\\\\')
  for i, line in ipairs(lines) do
    if not is_copy(words, line) then lines[i] = put_in_line(words, line, level) end
  end
  return table.concat(lines, '\\\\')
end

-- ---------------------------------------------------------------- one line
-- the clauses, and the names that a line has for them; modules add theirs
local CLAUSE = { ['\\at'] = 'at', ['\\for'] = 'for_', ['\\where'] = 'where',
  ['\\on'] = 'area', ['\\wire'] = 'wire', ['\\face'] = 'face' }
Read.CLAUSE = CLAUSE                               -- for the test that no word has two meanings
local extra = {}
-- Clauses of modules:  Read.clause 'along'  makes  line.along  the ranges behind  \along .
function Read.clause(...)
  for _, name in ipairs { ... } do CLAUSE['\\' .. name], extra[name] = name, true end
end

-- The text before the first keyword, then every clause.  Options may also stand behind what a
-- line is about:  T \at (1,2) : red .
local PLACES = S.set 'at area wire face'
local function clauses(s)
  local out, i, from, key = { options = '' }, 1, 1, 'head'
  local function close(last)
    local text = S.trim(s:sub(from, last))
    if PLACES[key] or extra[key] then
      local parts = S.divide(text, ':')
      text = S.trim(table.remove(parts, 1))
      if #parts > 0 then out.options = out.options .. ':' .. table.concat(parts, ':') end
    end
    if out[key] then S.fail('two  \\%s  in one line:  %s', key:gsub('_', ''), S.trim(s)) end
    out[key] = text
  end
  while i <= #s do
    local t, j = S.token(s, i)
    if CLAUSE[t] then
      close(i - 1)
      key, from = CLAUSE[t], j
    end
    i = j
  end
  close(#s)
  return out
end

-- coarse=2 ,  coarse=2x1 : the columns and rows of a block
function Read.grain(text, plane, env)
  if not text then return nil end
  local list = S.split(text, 'x')
  local a = Number.value(list[1], env)
  local b = list[2] and Number.value(list[2], env) or plane and a or 1
  if a < 1 or b < 1 or a % 1 + b % 1 > 0 then S.fail('coarse=%s is not a number of sites', text) end
  return { a, b }
end

-- text : options : options ;  .source  is what was written
local function head(s)
  local parts = S.divide(s, ':')
  local inner = S.divide(S.unbrace(S.trim(parts[1])), ':')         -- {label : options}
  if #inner > 1 then parts = table.move(parts, 2, #parts, #inner + 1, inner) end
  local cell = { text = S.trim(parts[1]), mods = {}, source = table.concat(parts, ':') }
  for k = 2, #parts do for _, o in ipairs(S.options(parts[k])) do table.insert(cell.mods, o) end end
  return cell
end
-- the text and the options before its clauses, see head
Read.head = head

-- A text in a source where it means only itself, as a cell, as a name of a wire or as the value of an option.
-- Whatever could be read in another way,  -  a,b  none  \cap , has braces, and two pairs if one is taken away
-- first:  a:b  \text{a} .  S.bare  takes them off.
function Read.itself(text)
  local bare = text:gsub('%b{}', '1'):gsub('([_^]%s*)\\%a+', '%11')              -- indices are harmless
  if S.is_words(text) or bare:find ':' or text:find '^{.*:' then return '{{' .. text .. '}}' end
  local is_name = bare:match "^\\?%a+[%d_^'][%w_^' ]*$" or text:match '^%a+$' or text:match '^%d*$'
  return is_name and text ~= 'none' and text or '{' .. text .. '}'
end

-- ---------------------------------------------------------------- matrix rows
-- [ ... ]_{text} marks a region and \{ ... \}_{text} a brace; the options of the last cell
-- may stand before or after the bracket
local BRACKET = {
  { open = '[', close = ']', type = 'region' }, { open = '\\{', close = '\\}', type = 'brace' },
}
local function read_row(line)
  local row, open = {}, nil
  for j, raw in ipairs(S.split(line, '&')) do
    raw = S.trim(raw)
    for _, b in ipairs(BRACKET) do
      if raw:sub(1, #b.open) == b.open then
        open = { type = b.type, first = j, sign = b.close }
        raw = S.trim(raw:sub(#b.open + 1))
      end
    end
    local bracket, cut = open, open and S.split(raw, open.sign, 2) or {}
    if cut[2] then
      local after = S.split(cut[2], ':', 2)
      raw = cut[1] .. (after[2] and ' : ' .. after[2] or '')
      open.close, open = S.trim(after[1]), nil
    end
    row[j] = head(raw)
    row[j].bracket = bracket and bracket.close and bracket or nil
  end
  return row
end

local function is_free(c)
  for key in pairs(c) do if key ~= 'head' and key ~= 'options' then return true end end
  return false
end

-- the rows of a picture: matrix rows (lists of cells) and free lines (clauses)
local function read_lines(body)
  local matrix, free = {}, {}
  for _, text in ipairs(S.split(body, '\\\\')) do if S.trim(text) ~= '' then
    local line, coarse = coarse_line(text)
    if is_free(clauses(line)) then
      for _, part in ipairs(S.split(line, '&')) do
        local c = clauses(part)
        if not is_free(c) then S.fail('is a \\\\ missing behind  %s ? A line has no cells', S.trim(part)) end
        c.coarse, free[#free + 1] = coarse, c
      end
    else
      matrix[#matrix + 1] = read_row(line)
      matrix[#matrix].coarse = coarse
    end
  end end
  return matrix, free
end

-- For a language with statements of its own: these, with loops carried out, and the free lines.
-- What a loop makes of one statement stands in one line.
function Read.statements(body, words, between)
  local own, free = {}, {}
  for _, line in ipairs(S.split(put_in(words, body, 1), '\\\\')) do if S.trim(line) ~= '' then
    local c = clauses(line)
    local loop, where = c.for_, c.where
    c.for_, c.where = nil, nil
    if is_free(c) then free[#free + 1] = line
    elseif loop then
      local made = {}
      Number.each(loop, where, nil, function(env)
        made[#made + 1] = put_in(words, Number.fill(c.head, env), 1)
      end)
      own[#own + 1] = table.concat(made, between)
    else own[#own + 1] = c.head end
  end end
  return own, free
end

-- ---------------------------------------------------------------- repeated columns
local DOTS = S.set [[\cdots \dots \ldots]]

-- what a column says, without the names of indices
local function column_key(matrix, j)
  local key = {}
  for i, row in ipairs(matrix) do
    local mods = {}
    for k, o in ipairs(row[j].mods) do
      mods[k] = o.key .. '=' .. ((o.value == 'none' or tonumber(o.value or '')) and o.value or '')
    end
    table.sort(mods)
    key[i] = S.key(S.label(row[j].text)) .. ':' .. table.concat(mods, ',')
  end
  return table.concat(key, ' // ')
end

local function is_dots(matrix, j)
  local dots = false
  for _, row in ipairs(matrix) do
    if DOTS[row[j].text] then dots = true elseif row[j].text ~= '' then return false end
  end
  return dots
end

-- the length of the shortest block that stands on both sides of column j
local function period(matrix, j, width)
  for p = 1, math.min(j - 1, width - j) do
    local same = true
    for k = 1, p do same = same and column_key(matrix, j - p + k - 1) == column_key(matrix, j + k) end
    if same then return p end
  end
  S.fail('the columns beside the dots differ, so the repeated block is not known')
end

-- replace a column of dots by copies of the block beside it
local function repeat_columns(matrix, copies)
  local width, one_lattice = 0, true
  for _, row in ipairs(matrix) do
    width, one_lattice = math.max(width, #row), one_lattice and row.coarse == matrix[1].coarse
  end
  for _, row in ipairs(matrix) do for j = #row + 1, width do row[j] = { text = '', mods = {} } end end
  local j = 1
  while j <= width do
    if is_dots(matrix, j) then
      if not one_lattice then S.fail('dots cannot be repeated in rows of several lattices') end
      local p = period(matrix, j, width)
      for _, row in ipairs(matrix) do
        table.remove(row, j)
        for k = 0, p * copies - 1 do
          local c = row[j - p + k % p]
          local mods = { table.unpack(c.mods) }
          table.insert(row, j + k, { id = c.id, text = c.text, mods = mods, copied = true })
        end
      end
      width, j = width - 1 + p * copies, j + p * copies
    else j = j + 1 end
  end
end

-- ---------------------------------------------------------------- references
local function reference(s, env)
  s = S.trim(s)
  if Number.is_point(s, env) then return Number.point(s, env) end
  return Number.fill(s, env)
end

-- A..C  or  (1,2)..(3,2) ; B.right  alone is a range too
local function range(s, env)
  local ends = S.split(s, '..', 2)
  return { reference(ends[1], env), ends[2] and reference(ends[2], env) }
end

-- A list of things that  read  can read;  { (45*k:2) \for k=0..7 }  stands for all it makes.
local function list_of(read, s, env)
  local out = {}
  for _, x in ipairs(S.list(s)) do
    local c = x:sub(1, 1) == '{' and clauses(S.unbrace(x))
    if c and c.for_ then
      Number.each(c.for_, c.where, env, function(inner)
        for _, y in ipairs(list_of(read, c.head, inner)) do out[#out + 1] = y end
      end)
    else out[#out + 1] = read(S.unbrace(x), env) end
  end
  return out
end
local function ranges(s, env) return list_of(range, s, env) end

-- \wire A.right, B, (3,2)  is one wire;  \wire A--B--C, D--E  are two
local function ways(list)
  local out, several = {}, false
  for i, r in ipairs(list) do
    local stops = #r == 1 and type(r[1]) == 'string' and S.divide(r[1], '--') or {}
    if #stops > 1 then
      several, out[i] = true, {}
      for k, x in ipairs(stops) do out[i][k] = { reference(x) } end
    end
  end
  if not several then return { list } end
  for i, r in ipairs(list) do
    if not out[i] then
      local end_ = type(r[1]) == 'table' and Number.text(r[1]) or r[1]
      S.fail('%s  is no wire;  A--B, B--C  are two, and  A, B, C  is one', end_)
    end
  end
  return out
end

-- the open legs of a side:  down , or some of them,  down_3
local function side(s, env)
  local word, count, which = S.leg(s)
  if count or not (Space.DIR[word] or Space.DIAGONAL[word]) then return nil end
  return { side = word, which = which and Number.values(which, env) }
end

-- ---------------------------------------------------------------- free lines
-- Without a place the variables of its loop are one: x, y, z are the coordinates, others are in order.
local AXIS = { x = 1, y = 2, z = 3 }
local function site_of(vars, env)
  local site = {}
  for k, name in ipairs(vars) do site[AXIS[name] or k] = env[name] end
  if site[2] or site[3] then site[1], site[2] = site[1] or 1, site[2] or 1 end
  return site
end

-- A free line for one choice of its variables.  It is added to the cells, the wires or, when a
-- module has to place it, the lines.
local function add_cell(out, c, env, vars, how, at, repeated)
  local cell = head(Number.fill(c.head .. ' ' .. c.options, env))
  local grain = Read.grain(c.coarse or how.coarse, how.plane, env)
  local function places(text)
    local list = ranges(text, env)
    for _, r in ipairs(list) do for _, p in ipairs(r) do
      if type(p) == 'table' then p.grain = grain end
    end end
    return list
  end
  out.free = out.free + 1
  cell.free, cell.id, cell.grain, cell.repeated = true, 'free ' .. out.free, grain, repeated
  if c.wire then
    for _, path in ipairs(ways(places(c.wire))) do
      out.wires[#out.wires + 1] = setmetatable({ path = path }, { __index = cell })
    end
    return
  end
  for name in pairs(extra) do if c[name] then
    cell[name] = places(c[name])
    out.lines[#out.lines + 1] = cell
    return
  end end
  if c.face then cell.corners = places(c.face)
  elseif c.area then cell.area = places(c.area)
  elseif at then
    if type(at) == 'string' then
      cell.rim = side(at, env)
      if cell.rim then out.caps[#out.caps + 1] = cell; return end
      cell.on = at
      out.lines[#out.lines + 1] = cell
      return
    end
    cell.site = at
  else cell.site = site_of(vars, env) end
  if cell.site then cell.site.grain = grain end
  out[#out + 1] = cell
end

-- \cell{x} : options \at places :  copies of what the word stands for.  Its arguments have the values of
-- the variables here; the variables themselves are unknown in it.  Without  \at  these are the place, as
-- for a tensor.
local function add_copies(out, c, env, vars, how, places)
  local word = Number.fill(c.head, env)
  local text, i = definition_at(how.words, word, 1)
  local given = S.trim(word:sub(i) .. ' ' .. c.options)
  if given:match '^[^:]' then S.fail('only options stand between a word and  \\at :  %s', given) end
  local options, name = {}, nil
  for _, o in ipairs(head(given).mods) do
    if o.key == 'name' and not o.style then name = o.value else options[#options + 1] = o.text end
  end
  text = with_options(text, table.concat(options, ', '))
  local inner = setmetatable({ coarse = c.coarse or how.coarse }, { __index = how })
  for _, at in ipairs(places) do
    if type(at) == 'string' then S.fail('a copy stands at points, not at  %s', at) end
    Copy.add(out, Read.cells(text, inner), {
      place = at, name = name, repeated = #vars > 0 or #places > 1,
      grain = Read.grain(inner.coarse, how.plane, env), clauses = extra, V = how.plane and 2 or 3,
    })
  end
end

-- one tensor for every place behind \at
local function add_line(out, c, env, vars, how)
  local places = c.at and list_of(reference, c.at, env) or {}
  if (c.at or c.for_) and definition_at(how.words, c.head, 1) then
    return add_copies(out, c, env, vars, how, c.at and places or { site_of(vars, env) })
  end
  for _, at in ipairs(places) do add_cell(out, c, env, vars, how, at, #vars > 0 or #places > 1) end
  if not c.at then add_cell(out, c, env, vars, how, nil, #vars > 0) end
end

-- Every cell of a picture.  how.copies puts that many copies of a block in place of the dots;
-- how.words are the definitions, how.env the variables of the whole picture, how.coarse its
-- lattice if it is not that of the sites; how.plane says whether it is one of rows and columns.
function Read.cells(body, how)
  local matrix, free = read_lines(put_in(how.words, body, 1))
  for i, row in ipairs(matrix) do for j, cell in ipairs(row) do cell.id = i .. ',' .. j end end
  if how.copies then repeat_columns(matrix, how.copies) end
  local out = { rows = 0, cols = 0, free = 0, lines = {}, wires = {}, caps = {}, names = {}, drawn = {} }
  for _, row in ipairs(matrix) do
    local grain = Read.grain(row.coarse or how.coarse, how.plane, how.env)
    local wide, tall = table.unpack(grain or Space.SITE)
    for j, cell in ipairs(row) do
      cell.row, cell.col, cell.grain = out.rows + 1, wide * (j - 1) + 1, grain
      out[#out + 1] = cell
    end
    out.rows, out.cols = out.rows + tall, math.max(out.cols, wide * #row)
  end
  for _, c in ipairs(free) do
    if c.for_ then
      Number.each(c.for_, c.where, how.env, function(env, vars) add_line(out, c, env, vars, how) end)
    elseif c.where then S.fail('\\where needs a \\for:  %s', c.where)
    else add_line(out, c, how.env, {}, how) end
  end
  Copy.settle(out, extra)
  return out
end

return Read
