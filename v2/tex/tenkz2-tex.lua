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
local Source = require_tenkz 'source'
local Check = require_tenkz 'check'
local Change = require_tenkz 'change'
local Tex = {}

-- ---------------------------------------------------------------- handing code to TeX
local latex = luatexbase.registernumber 'catcodetable@latex'
local function put(code) tex.sprint(latex, (code:gsub('%%?\n', ' '))) end

local function plain(text) return (text:gsub('\\', '\\string\\'):gsub('[#%%]', '')) end
local function report(e)
  put('\\PackageError{tenkz2}{' .. plain(type(e) == 'table' and e.tenkz or tostring(e)) .. '}{}')
end
local function warn(text) put('\\PackageWarning{tenkz2}{' .. plain(text) .. '}') end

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

-- ---------------------------------------------------------------- proofs
-- Proofs are checked while they are typeset, against the labelled equations of the whole
-- document, which are read from its main file.
local function start_proofs(T)
  local main, rules, changes
  function T.main_file(path) main = path end

  local function known_rules()
    if rules then return rules end
    local ok, found = pcall(function() return (Source.rules(T.world, Source.load(main))) end)
    rules = ok and found or {}
    return rules
  end

  function T.proof(text)
    local ok, results, list = pcall(Check.proof, T.world, known_rules(), text)
    changes = ok and list or {}
    for k, r in ipairs(ok and results or {}) do if r.status == 'wrong' then
      warn(('step %d of the proof, by  %s , does not follow: %s'):format(k, r.reason, r.why))
    end end
  end

  -- what the next step changes in the next picture, inside a proof
  function T.next_change() return changes and table.remove(changes, 1) end
end

-- ---------------------------------------------------------------- what TeX calls
-- T is the compiler with the world of this document
function Tex.start(T)
  T.world.is_tikz = is_tikz
  start_proofs(T)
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
  function T.read(command, options, body)
    local change = #stack == 0 and T.next_change()
    local ok, e = pcall(function()
      local net = N.elaborate(T.world, { command = command, opt = options, body = body })
      if change then Change.show(net, change) end
      if net.unanswered then warn(net.unanswered) end
      stack[#stack + 1] = { net = net, texts = Size.texts(net), sizes = {} }
      for i, t in ipairs(stack[#stack].texts) do
        local style = t.style == 'T' and '\\textstyle ' or '\\scriptstyle '
        put('\\setbox\\tnbox\\hbox{\\tnlabels$' .. style .. S.tex(t.text) .. '$}')
        put('\\directlua{tenkz.size(' .. i .. ')}')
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
