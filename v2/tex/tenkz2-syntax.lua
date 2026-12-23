-- tenkz2, syntax: TeX source to a list of placed cells.  No types, no lengths.
local S = {}

function S.fail(...) error({ tenkz = string.format(...) }, 0) end

-- ---------------------------------------------------------------- scanning
-- One token starting at i: a control word, an escaped sign, a {group} or a character.
local function token(s, i)
  local c = s:sub(i, i)
  if c == '\\' then
    local w = s:match('^\\%a+', i)
    if w then return w, i + #w + #s:match('^%s*', i + #w) end
    return s:sub(i, i + 1), i + 2
  elseif c == '{' then
    local depth, j = 0, i
    while j <= #s do
      local d = s:sub(j, j)
      if d == '\\' then j = j + 1
      elseif d == '{' then depth = depth + 1
      elseif d == '}' then depth = depth - 1; if depth == 0 then return s:sub(i, j), j + 1 end end
      j = j + 1
    end
    S.fail('unbalanced braces in  %s', s)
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

-- commas inside (...) and [...] do not separate
function S.list(s)
  local out, item = {}, nil
  local function balanced(x)
    return select(2, x:gsub('[%(%[]', '')) <= select(2, x:gsub('[%)%]]', ''))
  end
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
local extra = {}                 -- clauses of modules:  S.clause('along', f)  with  f(line, argument)
function S.clause(name, f) CLAUSE['\\' .. name] = name; extra[name] = f end
local function clauses(s)          -- the text before the first keyword, then every clause
  local out, i, from, key = {}, 1, 1, 'head'
  while i <= #s do
    local t, j = token(s, i)
    if CLAUSE[t] then out[key] = S.trim(s:sub(from, i - 1)); key, from = CLAUSE[t], j end
    i = j
  end
  out[key] = S.trim(s:sub(from))
  return out
end

-- label : modifiers : modifiers
local function head(s, cell)
  local parts = S.split(s, ':')
  cell.text = S.trim(parts[1]); cell.mods = cell.mods or {}
  for k = 2, #parts do for _, o in ipairs(S.options(parts[k])) do table.insert(cell.mods, o) end end
  return cell
end

-- replace bound variables in a label: A_{x+1} \for x=1..3
local instantiate
function instantiate(s, env)
  local out, i = {}, 1
  while i <= #s do
    local t, j = token(s, i)
    if t:sub(1, 1) == '{' then
      local parts = S.split(t:sub(2, -2), ',')
      for k, part in ipairs(parts) do
        local bound, ok, v = false
        for w in part:gmatch('%a+') do bound = bound or env[w] ~= nil end
        if bound and not part:find('[\\_^]') then ok, v = pcall(S.value, part, env) end
        parts[k] = ok and type(v) == 'number' and string.format('%.14g', v) or instantiate(part, env)
      end
      t = '{' .. table.concat(parts, ',') .. '}'
    elseif t:match('^%a$') then            -- a whole word is a variable or is left alone
      local word = s:match('^%a+', i); j = i + #word
      t = env[word] ~= nil and string.format('%.14g', env[word]) or word
    elseif t:match('^\\%a') then t = t .. ' ' end
    out[#out + 1] = t; i = j
  end
  return table.concat(out)
end

-- all values of  x=1..4, y=0..x
local function each(bindings, where, visit)
  local vars = S.options(bindings)
  local env = {}
  local function go(k)
    if k > #vars then
      if not where or S.value((where:gsub('([^<>~!=])=([^=])', '%1==%2')), env) then visit(env, vars) end
      return
    end
    local name, range = vars[k].key, vars[k].value or S.fail('\\for needs a range:  %s', bindings)
    local a, b = range:match('^(.-)%.%.(.*)$')
    if a then
      local b2, step = b:match('^(.-)%.%.(.*)$')
      step = step and S.value(step, env) or 1
      for v = S.value(a, env), S.value(b2 or b, env), step do env[name] = v; go(k + 1) end
    else for _, x in ipairs(S.list(range)) do env[name] = S.value(x, env); go(k + 1) end end
    env[name] = nil
  end
  go(1)
end

local function special(c) for name in pairs(extra) do if c[name] then return name end end end
-- The rows of a picture: matrix rows (lists of raw cells) and free rows (clauses).
function S.rows(body)
  local matrix, free = {}, {}
  for _, line in ipairs(S.split(body, '\\\\')) do
    if S.trim(line) ~= '' then
      local c = clauses(line)
      if c.at or c.for_ or c.over or c.wire or c.face or special(c) then
        for _, part in ipairs(S.split(line, '&')) do free[#free + 1] = clauses(part) end
      else
        local row, open, kind = {}, nil, nil
        for j, raw in ipairs(S.split(line, '&')) do
          raw = S.trim(raw)
          local cell = { mods = {} }
          -- [ ... ]_{text} marks a region and \{ ... \}_{text} a brace
          if raw:sub(1, 1) == '[' then open, kind = j, 'region'; raw = S.trim(raw:sub(2))
          elseif raw:sub(1, 2) == '\\{' then open, kind = j, 'brace'; raw = S.trim(raw:sub(3)) end
          if open then
            cell.region, cell.mark = open, kind
            local cut = S.split(raw, kind == 'brace' and '\\}' or ']', 2)
            if cut[2] then          -- the options may stand before or after the bracket
              local after = S.split(cut[2], ':', 2)
              raw = cut[1] .. (after[2] and (' : ' .. after[2]) or '')
              cell.close = S.trim(after[1]); open = nil
            end
          end
          row[j] = head(raw, cell)
        end
        matrix[#matrix + 1] = row
      end
    end
  end
  return matrix, free
end

function S.has_dots(body) return body:find('\\c?dots%A') or body:find('\\c?dots$') or body:find('\\vdots') end
local DOTS = { ['\\cdots'] = true, ['\\dots'] = true, ['\\ldots'] = true }
S.DOTS = DOTS

-- Replace a column of dots by copies of the shortest block that repeats on both sides of it.
function S.expand(matrix, copies)
  local width = 0
  for _, row in ipairs(matrix) do width = math.max(width, #row) end
  for _, row in ipairs(matrix) do for j = #row + 1, width do row[j] = { text = '', mods = {} } end end
  local function key(j)
    local k = {}
    for i, row in ipairs(matrix) do
      local m = {}
      for _, o in ipairs(row[j].mods) do m[#m + 1] = o.key .. '=' .. (o.value == 'none' and 'none' or tonumber(o.value or '') and o.value or '') end
      table.sort(m); k[i] = S.key(label(row[j].text)) .. ':' .. table.concat(m, ',')
    end
    return table.concat(k, ' // ')
  end
  local j = 1
  while j <= width do
    local dots, only = false, true
    for _, row in ipairs(matrix) do
      if DOTS[row[j].text] then dots = true elseif row[j].text ~= '' then only = false end
    end
    if dots and only then
      local period
      for p = 1, j - 1 do
        if j + p > width then break end
        local same = true
        for k = 1, p do same = same and key(j - p + k - 1) == key(j + k) end
        if same then period = p; break end
      end
      if not period then S.fail('the columns beside the dots differ, so the repeated block is not known') end
      for _, row in ipairs(matrix) do
        local new = {}
        for k = 1, j - 1 do new[#new + 1] = row[k] end
        for _ = 1, copies do for k = j - period, j - 1 do
          local mods = {}                    -- index names belong to one copy only
          for _, o in ipairs(row[k].mods) do mods[#mods + 1] = o end
          new[#new + 1] = { text = row[k].text, mods = mods, copied = true }
        end end
        for k = j + 1, width do new[#new + 1] = row[k] end
        for k = 1, math.max(#row, #new) do row[k] = new[k] end
      end
      width = width - 1 + period * copies; j = j + period * copies
    else j = j + 1 end
  end
  return matrix
end

-- Every cell with its site.  Matrix cells get (column, -row); free cells their own site.
function S.cells(body, copies)
  local matrix, free = S.rows(body)
  if copies then S.expand(matrix, copies) end
  local out = { rows = #matrix, cols = 0, lines = {}, wires = {} }
  for i, row in ipairs(matrix) do
    out.cols = math.max(out.cols, #row)
    for j, cell in ipairs(row) do cell.row, cell.col = i, j; out[#out + 1] = cell end
  end
  for _, c in ipairs(free) do
    local function add(env, vars)
      local cell = head(env and instantiate(c.head, env) or c.head, {})
      local name = special(c)
      if name then
        extra[name](cell, env and instantiate(c[name], env) or c[name]); out.lines[#out.lines + 1] = cell; return
      end
      if c.wire then                       -- \wire A.right, B, (3,2) : options
        local w = S.split(env and instantiate(c.wire, env) or c.wire, ':', 2)
        out.wires[#out.wires + 1] = { path = S.list(w[1]), options = S.options(w[2] or '') }; return
      end
      if c.face then                       -- \face (1,1), (2,1), (2,2)
        cell.corners = {}
        for i, p in ipairs(S.list(c.face)) do cell.corners[i] = p:sub(1, 1) == '(' and S.point(p, env) or p end
        cell.site = { 0, 0 }
      elseif c.over then                   -- \over (1,1)..(4,1), (4,2)
        cell.boxes = {}
        for i, part in ipairs(S.list(c.over)) do
          local a, b = part:match('^(.-)%.%.%s*(%(.*)$')
          a, b = S.point(a or part, env), S.point(b or a or part, env)
          if #a == 1 then a[2], b[2] = 1, 1 end
          cell.back = a[1] > b[1] + 1e-6 or math.abs(a[1] - b[1]) < 1e-6 and a[2] > b[2]
          for k = 1, #a do if a[k] > b[k] then a[k], b[k] = b[k], a[k] end end
          cell.boxes[i] = { a, b }
        end
        cell.site = cell.boxes[1][1]
      elseif c.at then cell.site = S.point(c.at, env)
      else cell.site = {}; for k, v in ipairs(vars) do cell.site[k] = env[v.key] end end
      if #cell.site == 1 then cell.site[2] = 1 end
      out[#out + 1] = cell
    end
    if c.for_ then each(c.for_, c.where, add) else add(nil, {}) end
  end
  return out
end

return S
