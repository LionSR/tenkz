-- tenkz2, arithmetic: an expression of numbers and names, in the words that every program understands, and as
-- a tree.  A tree has no brackets: who writes it puts them where they are needed.
--
--   { 'number', '2.5' }   { 'name', 'theta' }   { 'sin', tree }   { '-', tree }
--   { '+', tree, tree }   and the same with  - * / **
local S = require_tenkz 'syntax'
local Arithmetic = {}

-- how strongly a sign binds;  minus  is the one before a number, so that  -2**2  is -4
Arithmetic.binds = { ['+'] = 1, ['-'] = 1, ['*'] = 2, ['/'] = 2, minus = 3, ['**'] = 4 }
-- the functions that every program has
Arithmetic.functions = { sin = math.sin, cos = math.cos, tan = math.tan, exp = math.exp, sqrt = math.sqrt,
                         log = math.log }
local BINDS, FUNCTION = Arithmetic.binds, Arithmetic.functions

-- ---------------------------------------------------------------- reading
-- Each reader takes a place and gives a tree and the place behind it, or nothing.
local sum

local function number(s, i)
  local j = s:match('^%d+%.?%d*()', i) or s:match('^%.%d+()', i)
  j = j and s:match('^[eE][+-]?%d+()', j) or j
  if j and not s:find('^[%w_.]', j) then return { 'number', s:sub(i, j - 1) }, j end
end

local function factor(s, i)
  i = s:match('^%s*()', i)
  local word, j = s:match('^([%a_][%w_]*)()', i)
  local open = s:match('^%s*%(()', j or i)
  if open and (not word or FUNCTION[word]) then
    local inner, k = sum(s, open, 0)
    k = inner and s:match('^%s*%)()', k)
    if k then return word and { word, inner } or inner, k end
  elseif word and not open and not FUNCTION[word] then return { 'name', word }, j
  elseif not word then return number(s, i) end
end

-- what is held together by signs that bind at least so strongly
function sum(s, i, least)
  local tree
  local minus = s:match('^%s*%-()', i)
  if minus then
    tree, i = sum(s, minus, BINDS.minus)
    tree = tree and { '-', tree }
  else tree, i = factor(s, i) end
  while tree do
    local sign, j = s:match('^%s*(%*%*)()', i)
    if not sign then sign, j = s:match('^%s*([+*/-])()', i) end
    if not sign or BINDS[sign] < least then break end
    local right
    right, i = sum(s, j, sign == '**' and BINDS.minus or BINDS[sign] + 1)
    tree = right and { sign, tree, right }
  end
  return tree, i
end

-- the tree of an expression, or nothing if it is none
function Arithmetic.tree(s)
  local tree, behind = sum(s, 1, 0)
  return tree and not s:find('%S', behind) and tree or nil
end

-- ---------------------------------------------------------------- writing
-- a part of an expression, in brackets if it does not bind so strongly
local function words(tree, least)
  local op, a, b = table.unpack(tree)
  if op == 'number' or op == 'name' then return a
  elseif FUNCTION[op] then return op .. '(' .. words(a, 0) .. ')' end
  local binds, out = b and BINDS[op] or BINDS.minus, nil
  if not b then out = '-' .. words(a, binds + 1)
  elseif op == '**' then out = words(a, binds + 1) .. op .. words(b, BINDS.minus)
  else out = words(a, binds) .. op .. words(b, binds + 1) end
  return binds < least and '(' .. out .. ')' or out
end
-- the expression of a tree
function Arithmetic.words(tree) return words(tree, 0) end

-- the same expression without spaces and brackets that it does not need, or nothing if it is none
function Arithmetic.plain(s)
  local tree = Arithmetic.tree(s)
  return tree and words(tree, 0)
end

-- the tree with  put(name)  in place of every name in it, if there is any
function Arithmetic.renamed(tree, put)
  if tree[1] == 'number' then return tree
  elseif tree[1] == 'name' then return tree[2] ~= 'pi' and put(tree[2]) or tree end
  return { tree[1], Arithmetic.renamed(tree[2], put), tree[3] and Arithmetic.renamed(tree[3], put) }
end

-- ---------------------------------------------------------------- numbers
local DO = {
  ['+'] = function(x, y) return x + y end, ['-'] = function(x, y) return x - y end,
  ['*'] = function(x, y) return x * y end, ['/'] = function(x, y) return x / y end,
  ['**'] = function(x, y) return x ^ y end,
}

-- the number of a tree; nothing if it has a name
function Arithmetic.value(tree)
  local op, a, b = table.unpack(tree)
  if op == 'number' then return tonumber(a) + .0
  elseif op == 'name' then return a == 'pi' and math.pi or nil end
  local x, y = Arithmetic.value(a), b and Arithmetic.value(b)
  if not x or b and not y then return nil end
  return b and DO[op](x, y) or FUNCTION[op] and FUNCTION[op](x) or -x
end

-- In a picture, in the format and in OpenQASM 2 all numbers are real.  In OpenQASM 3 some are whole, and
-- there  3*1/2  is 1.  This is the number of a tree if its type is a whole one; where the result of two of
-- them is none that both kinds of numbers have,  differs(tree)  is called.
local function whole(tree, differs)
  local op, a, b = table.unpack(tree)
  if op == 'number' then return not a:find '[.eE]' and tonumber(a) or nil
  elseif op == 'name' then return nil end
  local x, y = whole(a, differs), b and whole(b, differs)
  if not x or b and not y or FUNCTION[op] then return nil
  elseif not b then return -x end
  local z = math.tointeger(DO[op](x + .0, y + .0))
  return z and math.abs(z) < 2^53 and z or differs(tree)
end

-- the part of a tree that means something else if some numbers are whole; nothing if there is none
function Arithmetic.uneven(tree)
  local where
  whole(tree, function(part) where = where or part end)
  return where
end

-- the first number of a tree becomes a real one, and all that is worked out from it
local function make_real(tree)
  while tree[1] ~= 'number' do tree = tree[2] end
  tree[2] = tree[2] .. '.0'
end

-- the expression of a tree in a language where some numbers are whole:  1/2  is  1.0/2
function Arithmetic.real(tree)
  tree = Arithmetic.tree(Arithmetic.words(tree))   -- another one, for it changes
  whole(tree, make_real)
  return Arithmetic.words(tree)
end

return Arithmetic
