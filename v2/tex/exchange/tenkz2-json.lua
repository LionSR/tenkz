-- tenkz2, JSON: tables as text and back.  A table is a list if it has a first entry or is an empty one;
-- an object that may be empty is not written.
local S = require_tenkz 'syntax'
local Json = {}

-- ---------------------------------------------------------------- writing
local function quote(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    return (c == '"' or c == '\\') and '\\' .. c or ('\\u%04x'):format(c:byte())
  end) .. '"'
end

local WIDTH = 100
-- The text of a value.  A table stands in one line if there is room for it; else every entry has a line of
-- its own, behind  indent .
function Json.write(v, indent)
  if type(v) == 'string' then return quote(v) end
  if type(v) == 'number' then return ('%.14g'):format(v) end
  if type(v) ~= 'table' then return tostring(v) end
  indent = indent or ''
  local out, list, inner = {}, v[1] ~= nil or next(v) == nil, indent .. '  '
  if list then for i, x in ipairs(v) do out[i] = Json.write(x, inner) end
  else for _, k in ipairs(S.sorted(v)) do out[#out + 1] = quote(k) .. ': ' .. Json.write(v[k], inner) end end
  local open, close, line = list and '[' or '{', list and ']' or '}', table.concat(out, ', ')
  if #inner + #line < WIDTH and not line:find '\n' then return open .. line .. close end
  return open .. '\n' .. inner .. table.concat(out, ',\n' .. inner) .. '\n' .. indent .. close
end

-- ---------------------------------------------------------------- reading
local ESCAPE = { n = '\n', t = '\t', r = '\r', b = '\b', f = '\f', ['"'] = '"', ['\\'] = '\\', ['/'] = '/' }
local value

local function fail(i, what) S.fail('JSON: %s at character %d', what, i) end

-- The character of a  \u  whose four digits begin at  i , and where it ends.  One that needs more than four
-- digits is written as two:  \ud835\udefc .
local function character(s, i)
  local function digits(k) return tonumber(s:match('^%x%x%x%x', k) or fail(k, 'a wrong \\u'), 16) end
  local high = digits(i)
  if high < 0xD800 or high > 0xDFFF then return utf8.char(high), i + 4 end
  local low = high < 0xDC00 and s:sub(i + 4, i + 5) == '\\u' and digits(i + 6) or 0
  if low < 0xDC00 or low > 0xDFFF then fail(i, 'one half of a character') end
  return utf8.char(0x10000 + (high - 0xD800) * 0x400 + low - 0xDC00), i + 10
end

local function text(s, i)
  local out = {}
  while true do
    local from, c, j = s:match('^([^"\\]*)(["\\])()', i)
    if not from then fail(i, 'a text does not end') end
    out[#out + 1] = from
    if c == '"' then return table.concat(out), j end
    local e = s:sub(j, j)
    if e == 'u' then out[#out + 1], i = character(s, j + 1)
    else out[#out + 1], i = ESCAPE[e] or fail(j, 'a wrong \\'), j + 1 end
  end
end

-- the entries of a list or an object up to the bracket  close ;  entry(i)  reads one of them
local function entries(s, i, close, entry)
  i = s:match('^%s*()', i)
  if s:sub(i, i) == close then return i + 1 end
  while true do
    i = s:match('^%s*()', entry(i))
    local c = s:sub(i, i)
    if c == close then return i + 1 elseif c ~= ',' then fail(i, 'a comma or ' .. close .. ' is missing') end
    i = i + 1
  end
end

local READ = {}
READ['"'] = function(s, i) return text(s, i + 1) end
READ['['] = function(s, i)
  local out = {}
  return out, entries(s, i + 1, ']', function(k)
    local x, j = value(s, k)
    out[#out + 1] = x == nil and fail(k, 'a null in a list') or x
    return j
  end)
end
READ['{'] = function(s, i)
  local out = {}
  return out, entries(s, i + 1, '}', function(k)
    k = s:match('^%s*"()', k) or fail(k, 'a name is missing')
    local key
    key, k = text(s, k)
    k = s:match('^%s*:()', k) or fail(k, 'a colon is missing')
    if out[key] ~= nil then fail(k, key .. ' has two values') end
    out[key], k = value(s, k)
    return k
  end)
end

function value(s, i)
  i = s:match('^%s*()', i)
  local read = READ[s:sub(i, i)]
  if read then return read(s, i) end
  local word, j = s:match('^([%w.+-]*)()', i)
  if word == 'true' or word == 'false' then return word == 'true', j end
  if word == 'null' then return nil, j end
  return word:find '^%-?%d[%d.eE+-]*$' and tonumber(word) or fail(i, 'a value is missing'), j
end

-- the value of a text; fails where it is no JSON
function Json.read(s)
  local v, i = value(s, 1)
  if s:find('%S', i) then fail(i, 'there is more behind the end') end
  return v
end

return Json
