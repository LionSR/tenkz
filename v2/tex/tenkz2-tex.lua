-- tenkz2, inside LuaLaTeX.
--
-- A picture is compiled in two halves, because only TeX can measure its texts: read() finds
-- the texts and asks TeX to set each in a box, size() takes the size of a box, and finish()
-- lays the picture out and hands it to TeX.  A text may hold a picture itself, so the pictures
-- under way are a stack.
--
-- Drawn code is kept under its key and written to  \jobname.tn  for the other engines.
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local Size = require_tenkz 'size'
local D = require_tenkz 'draw'
local Tex = {}

-- ---------------------------------------------------------------- handing code to TeX
local latex = luatexbase.registernumber 'catcodetable@latex'
local function put(code) tex.sprint(latex, (code:gsub('%%?\n', ' '))) end

local function report(e)
  local text = type(e) == 'table' and e.tenkz or tostring(e)
  put('\\PackageError{tenkz2}{' .. text:gsub('\\', '\\string\\'):gsub('[#%%]', '') .. '}{}')
end

-- ---------------------------------------------------------------- pictures already drawn
local saved, order = {}, {}
local function save(key, code)
  if not saved[key] then order[#order + 1] = key end
  saved[key] = code:gsub('%%?\n', ' ')
end

local function write_saved(job)
  local folder = status.output_directory and status.output_directory .. '/' or ''
  local f = io.open(folder .. job:gsub('"', '') .. '.tn', 'w')
  if not f then return end
  f:write('% Pictures of ' .. job .. ', compiled by tenkz2.  Submit this file with the source.\n')
  for _, key in ipairs(order) do f:write('\\tnsaved{', key, '}{', saved[key], '}\n') end
  f:close()
end

-- ---------------------------------------------------------------- what TikZ knows
-- An option of TikZ is a key, or something it takes for one: an arrow, a mixed colour, a
-- colour, a node shape.
local MACROS = { 'pgfk@/tikz/%s/.@cmd', 'pgfk@/tikz/%s', 'pgfk@/pgf/%s/.@cmd', 'pgfk@/pgf/%s',
                 'pgf@sh@s@%s', '\\color@%s' }
local function is_tikz(key)
  if key:find '[-<>!/]' then return true end
  for _, macro in ipairs(MACROS) do
    if token.is_defined(macro:format(key)) then return true end
  end
  return false
end

-- ---------------------------------------------------------------- what TeX calls
-- T is the compiler with the world of this document
function Tex.start(T)
  T.world.is_tikz = is_tikz
  function T.run(command, ...)
    local ok, e = pcall(T.declare[command], T.world, ...)
    if not ok then report(e) end
  end
  -- the colours of the theme; only `reason' is used outside of pictures
  function T.palette(key)
    local colours = D.palette(T.world, T.world.theme)
    local reason = colours:match '\\definecolor{reason}%b{}%b{}' or ''
    local code = '\\gdef\\tncolors{' .. colours .. '}' .. reason
    save(key, code)
    put(code)
  end

  -- .net .texts .sizes  of the pictures under way; false for one with an error
  local stack = {}
  function T.read(options, body)
    local ok, e = pcall(function()
      local net = N.elaborate(T.world, options, body)
      stack[#stack + 1] = { net = net, texts = Size.texts(net), sizes = {} }
      for i, t in ipairs(stack[#stack].texts) do
        local style = t.style == 'T' and '\\textstyle ' or '\\scriptstyle '
        put('\\setbox\\tnbox\\hbox{$' .. style .. S.tex(t.text) .. '$}\\directlua{tenkz.size(' .. i .. ')}')
      end
    end)
    if ok then return end
    stack[#stack + 1] = false
    report(e)
  end

  function T.size(i)
    local top, box, em = stack[#stack], tex.box.tnbox, tex.dimen.tnem
    local t = top.texts[i]
    top.sizes[t.style .. t.text] = { w = box.width / em, h = box.height / em, d = box.depth / em }
  end

  function T.finish(key)
    local top = table.remove(stack)
    if not top then return end
    local ok, code = pcall(D.draw, top.net, top.sizes)
    if not ok then return report(code) end
    save(key, code)
    put(code)
  end

  -- the open legs of the picture under way
  function T.signature()
    local top = stack[#stack]
    return top and top.net.signature or ''
  end

  T.save = write_saved
end

return Tex
