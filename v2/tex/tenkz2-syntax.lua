-- tenkz2, syntax: TeX source to a list of placed cells.  No types, no lengths.
local S = {}

function S.fail(...) error({ tenkz = string.format(...) }, 0) end

-- ---------------------------------------------------------------- scanning
local function group(s, i)                         -- the end of the group that begins at i
  local depth, j = 0, i
  while j <= #s do
    local c = s:sub(j, j)
    if c == '\\' then j = j + 1
    elseif c == '{' then depth = depth + 1
    elseif c == '}' then depth = depth - 1 end
    if depth == 0 then return j end
    j = j + 1
  end
  S.fail('unbalanced braces in  %s', s)
end

-- One token starting at i, and where the next one starts: a control word, an escaped sign,
-- a {group}, a "text" or a character.
local function token(s, i)
  local c = s:sub(i, i)
  if c == '\\' then
    local w = s:match('^\\%a+', i)
    if w then return w, i + #w + #s:match('^%s*', i + #w) end
    return s:sub(i, i + 1), i + 2
  elseif c == '{' then
    local j = group(s, i)
    return s:sub(i, j), j + 1
  elseif c == '"' and s:find('"', i + 1, true) then
    local j = s:find('"', i + 1, true)
    return s:sub(i, j), j + 1
  end
  local ch = s:match('^[%z\1-\127\194-\253][\128-\191]*', i) or c
  return ch, i + #ch
end
S.token = token

function S.trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end
function S.unbrace(s)
  s = S.trim(s)
  if s:sub(1, 1) == '{' then
    local g, j = token(s, 1)
    if j > #s then return S.trim(g:sub(2, -2)) end
  end
  return s
end

-- Split at a sign or control word that is not inside braces.
function S.split(s, sep, limit)
  local out, from, i = {}, 1, 1
  while i <= #s do
    local t, j = token(s, i)
    if (t == sep or (#sep == 2 and sep:sub(1, 1) ~= '\\' and s:sub(i, i + 1) == sep)) and not (limit and #out + 1 >= limit) then
      if t ~= sep then j = i + 2 end
      out[#out + 1] = s:sub(from, i - 1); from = j
    end
    i = j
  end
  out[#out + 1] = s:sub(from)
  return out
end

local function balanced(s)
  local bare = s:gsub('"[^"]*"', '')
  return select(2, bare:gsub('[%(%[]', '')) <= select(2, bare:gsub('[%)%]]', ''))
end
-- commas inside (...) and [...] do not separate
function S.list(s)
  local out, item = {}, nil
  for _, x in ipairs(S.split(s or '', ',')) do
    item = item and item .. ',' .. x or x
    if balanced(item) then out[#out + 1] = S.trim(item); item = nil end
  end
  if item then for _, x in ipairs(S.split(item, ',')) do out[#out + 1] = S.trim(x) end end
  if #out == 1 and out[1] == '' then return {} end
  return out
end
-- word, word=value, word[style], word[style]=value  as a list, so that the order is kept
function S.options(s)
  local out = {}
  for _, part in ipairs(S.list(s)) do
    if part ~= '' then
      local kv = S.split(part, '=', 2)
      local key, value, style = S.trim(kv[1]), kv[2] and S.unbrace(kv[2]), nil
      local word, inside = part:match('^([%a%d ]-)%s*(%b[])')
      if word and word ~= '' then
        key, style = word, inside:sub(2, -2)
        local rest = S.trim(part:sub(#part:match('^[%a%d ]-%s*%b[]') + 1))
        value = rest:sub(1, 1) == '=' and S.unbrace(rest:sub(2)) or nil
      end
      out[#out + 1] = { key = key, value = value, style = style }
    end
  end
  return out
end

-- ---------------------------------------------------------------- texts
-- A text is mathematics;  "words"  in it are words, and  \\  breaks their line.
function S.is_words(s) return s:sub(1, 1) == '"' or s:match('^\\text%s*{') ~= nil end
function S.is_vector(s) return s:sub(1, 1) == '|' or s:match('^\\langle%A') ~= nil end
function S.tex(s)
  if not s:find('"', 1, true) then return s end
  local out, i = {}, 1
  while i <= #s do
    local t, j = token(s, i)
    out[#out + 1] = #t > 1 and t:sub(1, 1) == '"' and '\\tnwords{' .. t:sub(2, -2) .. '}' or s:sub(i, j - 1)
    i = j
  end
  return table.concat(out)
end

-- ---------------------------------------------------------------- labels
-- A label as nested lists.  A_i^{\dagger} and A^\dagger_i are the same label.
local function label(s)
  local out, i = {}, 1
  local function item()
    while i <= #s and s:match('^[%s~]', i) do i = i + 1 end
    if i > #s then return end
    local t; t, i = token(s, i)
    if t:sub(1, 1) == '{' then return label(t:sub(2, -2)) end
    return t
  end
  while true do
    local t = item()
    if not t then break end
    if t == '^' or t == '_' then
      local a = item() or {}
      if type(a) ~= 'table' then a = { a } end
      local n = #out
      if t == '_' and out[n - 1] == '^' then
        table.insert(out, n - 1, a); table.insert(out, n - 1, '_')
      else out[n + 1] = t; out[n + 2] = a end
    elseif type(t) == 'table' and #t == 1 then out[#out + 1] = t[1]
    elseif t ~= '\\,' and t ~= '\\!' and t ~= '\\;' then out[#out + 1] = t end
  end
  return out
end
S.label = label
function S.key(l)
  if type(l) ~= 'table' then return l end
  local out = {}
  for i, x in ipairs(l) do out[i] = S.key(x) end
  return '{' .. table.concat(out, ' ') .. '}'
end

-- A label as base, complex conjugation and transposition:  V^\dagger is conjugate and
-- transposed, \bar V is conjugate, V^T is transposed.  Dots and signs are real.
local TRANSPOSE = { ['{T}'] = true, ['{\\top}'] = true, ['{\\mathsf T}'] = true, ['{\\mathrm T}'] = true, ['{\\intercal}'] = true, ['{t}'] = true }
local REAL = { ['\\bullet'] = true, ['\\circ'] = true, ['\\oplus'] = true, ['\\times'] = true, ['\\otimes'] = true }
function S.star(l)
  local base, conj, turned = {}, false, false
  for i, x in ipairs(l) do base[i] = x end
  if (base[1] == '\\bar' or base[1] == '\\overline') and #base >= 2 then
    table.remove(base, 1); conj = true
    if type(base[1]) == 'table' then             -- \overline{V_g}
      local inner = table.remove(base, 1)
      for i = #inner, 1, -1 do table.insert(base, 1, inner[i]) end
    end
  end
  local n = #base
  if n >= 3 and base[n - 1] == '^' then
    local k = S.key(base[n])
    if k == '{\\dagger}' then conj, turned = not conj, true
    elseif TRANSPOSE[k] then turned = true end
    if turned then base[n] = nil; base[n - 1] = nil end
  end
  if REAL[base[1]] then conj = false end
  return base, conj, turned
end

-- The nucleus of \bar{A}_i^{[k]} is A.
local ACCENT, FONT = {}, {}
for w in ('bar overline tilde widetilde hat widehat check breve dot ddot vec underline mathring'):gmatch('%a+') do ACCENT['\\' .. w] = true end
for w in ('mathcal mathbb mathbf mathrm mathsf mathfrak mathscr boldsymbol bm operatorname mathit text'):gmatch('%a+') do FONT['\\' .. w] = true end
function S.nucleus(s)
  s = S.trim(s)
  if s == '' then return '' end
  local t, i = token(s, 1)
  if t:sub(1, 1) == '{' then return S.nucleus(t:sub(2, -2)) end
  if ACCENT[t] then return S.nucleus(s:sub(i)) end
  if FONT[t] and i <= #s then local x = token(s, i); return t .. (x:sub(1, 1) == '{' and x or '{' .. x .. '}') end
  return t
end

-- ---------------------------------------------------------------- arithmetic
-- Expressions of \at, \for, \where and of views; angles are in degrees.
local FUN = { pi = math.pi, sqrt = math.sqrt, abs = math.abs, min = math.min, max = math.max,
  floor = math.floor, ceil = math.ceil, exp = math.exp, log = math.log, mod = function(a, b) return a - b * math.floor(a / b + 1e-9) end,
  sin = function(a) return math.sin(math.rad(a)) end, cos = function(a) return math.cos(math.rad(a)) end,
  tan = function(a) return math.tan(math.rad(a)) end,
  atan = function(y, x) return math.deg(math.atan(y, x or 1)) end }
local compiled = {}
function S.value(expr, env)
  local f = compiled[expr]
  if not f then
    local e = expr:gsub('\\le%s*', '<='):gsub('\\ge%s*', '>='):gsub('\\ne%s*', '~='):gsub('!=', '~='):gsub('\\cdot%s*', '*')
      :gsub('\\(%a+)', '%1'):gsub('[{}]', { ['{'] = '(', ['}'] = ')' }):gsub('(%d)%s*([%a(])', '%1*%2'):gsub('%*(and%A)', ' %1'):gsub('%*(or%A)', ' %1')
    if e:find('["\'%[;]') or e:find('function') then S.fail('cannot read the expression  %s', expr) end
    f = load('local _ENV = ... ; return ' .. e, '=expression', 't')
    if not f then S.fail('cannot read the expression  %s', expr) end
    compiled[expr] = f
  end
  local ok, v = pcall(f, setmetatable({}, { __index = function(_, k) local x = env and env[k]; if x == nil then x = FUN[k] end; return x end }))
  if not ok or v == nil then S.fail('cannot evaluate  %s', expr) end
  return v
end
-- (x, y) or (x, y, z)
function S.point(s, env)
  local inner = S.trim(s):match('^%((.*)%)$')
  if not inner then S.fail('a site is written (x,y) or (x,y,z), not  %s', s) end
  local p = {}
  for i, x in ipairs(S.list(inner)) do p[i] = S.value(x, env) end
  return p
end

-- ---------------------------------------------------------------- cells
local CLAUSE = { ['\\at'] = 'at', ['\\for'] = 'for_', ['\\where'] = 'where',
  ['\\over'] = 'over', ['\\wire'] = 'wire', ['\\face'] = 'face' }
-- clauses of modules:  S.clause('along', f)  with  f(line, argument, env)
local extra = {}
function S.clause(name, f) CLAUSE['\\' .. name] = name; extra[name] = f end

-- the text before the first keyword, then every clause
local function clauses(s)
  local out, i, from, key = {}, 1, 1, 'head'
  while i <= #s do
    local t, j = token(s, i)
    if CLAUSE[t] then out[key] = S.trim(s:sub(from, i - 1)); key, from = CLAUSE[t], j end
    i = j
  end
  out[key] = S.trim(s:sub(from))
  return out
end

-- text : options : options
local function head(s)
  local parts = S.split(s, ':')
  local cell = { text = S.trim(parts[1]), mods = {} }
  for k = 2, #parts do for _, o in ipairs(S.options(parts[k])) do table.insert(cell.mods, o) end end
  return cell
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
  for key in pairs(c) do if key ~= 'head' then return true end end
  return false
end

-- the rows of a picture: matrix rows (lists of cells) and free lines (clauses)
local function read_lines(body)
  local matrix, free = {}, {}
  for _, line in ipairs(S.split(body, '\\\\')) do if S.trim(line) ~= '' then
    if is_free(clauses(line)) then
      for _, part in ipairs(S.split(line, '&')) do free[#free + 1] = clauses(part) end
    else matrix[#matrix + 1] = read_row(line) end
  end end
  return matrix, free
end

-- ---------------------------------------------------------------- repeated columns
local DOTS = { ['\\cdots'] = true, ['\\dots'] = true, ['\\ldots'] = true }
function S.has_dots(body) return body:find('\\c?dots%A') or body:find('\\c?dots$') or body:find('\\vdots') end

-- what a column says, without the names of indices
local function column_key(matrix, j)
  local key = {}
  for i, row in ipairs(matrix) do
    local mods = {}
    for k, o in ipairs(row[j].mods) do
      mods[k] = o.key .. '=' .. ((o.value == 'none' or tonumber(o.value or '')) and o.value or '')
    end
    table.sort(mods)
    key[i] = S.key(label(row[j].text)) .. ':' .. table.concat(mods, ',')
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
function S.expand(matrix, copies)
  local width = 0
  for _, row in ipairs(matrix) do width = math.max(width, #row) end
  for _, row in ipairs(matrix) do for j = #row + 1, width do row[j] = { text = '', mods = {} } end end
  local j = 1
  while j <= width do
    if is_dots(matrix, j) then
      local p = period(matrix, j, width)
      for _, row in ipairs(matrix) do
        table.remove(row, j)
        for k = 0, p * copies - 1 do
          local c = row[j - p + k % p]
          table.insert(row, j + k, { text = c.text, mods = { table.unpack(c.mods) }, copied = true })
        end
      end
      width, j = width - 1 + p * copies, j + p * copies
    else j = j + 1 end
  end
end

-- ---------------------------------------------------------------- free lines
-- replace bound variables in a label: A_{x+1} \for x=1..3
local function instantiate(s, env)
  if not env then return s end
  local out, i = {}, 1
  while i <= #s do
    local t, j = token(s, i)
    if t:sub(1, 1) == '{' then
      local parts = S.split(t:sub(2, -2), ',')
      for k, part in ipairs(parts) do
        local bound, ok, v = false, false, nil
        for w in part:gmatch('%a+') do bound = bound or env[w] ~= nil end
        if bound and not part:find('[\\_^]') then ok, v = pcall(S.value, part, env) end
        parts[k] = ok and type(v) == 'number' and ('%.14g'):format(v) or instantiate(part, env)
      end
      t = '{' .. table.concat(parts, ',') .. '}'
    elseif t:match('^%a$') then                    -- a whole word is a variable or is left alone
      local word = s:match('^%a+', i)
      j = i + #word
      t = env[word] ~= nil and ('%.14g'):format(env[word]) or word
    elseif t:match('^\\%a') then t = t .. ' ' end
    out[#out + 1] = t
    i = j
  end
  return table.concat(out)
end
S.instantiate = instantiate

-- the values of  1..4 ,  0..x..2  or  1,3,7
local function range(s, env)
  local a, b = s:match('^(.-)%.%.(.*)$')
  local out = {}
  if not a then
    for i, x in ipairs(S.list(s)) do out[i] = S.value(x, env) end
    return out
  end
  local last, step = b:match('^(.-)%.%.(.*)$')
  for v = S.value(a, env), S.value(last or b, env), step and S.value(step, env) or 1 do out[#out + 1] = v end
  return out
end

-- all values of  x=1..4, y=0..x  with a condition
local function each(bindings, where, visit)
  local vars, env = S.options(bindings), {}
  where = where and where:gsub('([^<>~!=])=([^=])', '%1==%2')
  local function go(k)
    if not vars[k] then
      if not where or S.value(where, env) then visit(env, vars) end
      return
    end
    for _, v in ipairs(range(vars[k].value or S.fail('\\for needs a range:  %s', bindings), env)) do
      env[vars[k].key] = v
      go(k + 1)
    end
    env[vars[k].key] = nil
  end
  go(1)
end

-- a site is a point; everything else that a line refers to is a name
local function reference(s, env)
  s = S.trim(s)
  if s:match('^%b()$') then return S.point(s, env) end
  return instantiate(s, env)
end
local function references(s, env)
  local out = {}
  for i, x in ipairs(S.list(s)) do out[i] = reference(x, env) end
  return out
end

-- A free line for one choice of its variables.  It is added to the cells, the wires or, for
-- a clause of a module, the lines.
local function add_line(out, c, env, vars)
  if c.wire then                                   -- \wire A.right, B, (3,2) : options
    local w = S.split(instantiate(c.wire, env), ':', 2)
    out.wires[#out.wires + 1] = { path = S.list(w[1]), options = S.options(w[2] or '') }
    return
  end
  local cell = head(instantiate(c.head, env))
  cell.free = true
  for name, read in pairs(extra) do if c[name] then
    read(cell, instantiate(c[name], env))
    out.lines[#out.lines + 1] = cell
    return
  end end
  if c.face then cell.corners = references(c.face, env)       -- \face (1,1), (2,1), A
  elseif c.over then                               -- \over (1,1)..(4,1), A.right
    cell.over = {}
    for i, part in ipairs(S.list(c.over)) do
      local ends = S.split(part, '..', 2)
      cell.over[i] = { reference(ends[1], env), ends[2] and reference(ends[2], env) }
    end
  elseif c.at then cell.site = S.point(c.at, env)
  else
    cell.site = {}
    for k, v in ipairs(vars) do cell.site[k] = env[v.key] end
  end
  out[#out + 1] = cell
end

-- Every cell of a picture: .row and .col of a matrix cell, .site, .over or .corners of a
-- free one.
function S.cells(body, copies)
  local matrix, free = read_lines(body)
  if copies then S.expand(matrix, copies) end
  local out = { rows = #matrix, cols = 0, lines = {}, wires = {} }
  for i, row in ipairs(matrix) do
    out.cols = math.max(out.cols, #row)
    for j, cell in ipairs(row) do
      cell.row, cell.col = i, j
      out[#out + 1] = cell
    end
  end
  for _, c in ipairs(free) do
    if c.for_ then each(c.for_, c.where, function(env, vars) add_line(out, c, env, vars) end)
    else add_line(out, c, nil, {}) end
  end
  return out
end

return S
