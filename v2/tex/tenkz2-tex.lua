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
local Rows = require_tenkz 'rows'
local Tex = {}

-- ---------------------------------------------------------------- handing code to TeX
local latex = luatexbase.registernumber 'catcodetable@latex'
local function put(code) tex.sprint(latex, (code:gsub('%%?\n', ' '))) end

-- A message; every character of its text is only a character.  TeX has put a space behind every
-- control word of a text that it passed to Lua.
local function message(kind, text, rest)
  put('\\Package' .. kind .. '{tenkz2}{')
  tex.sprint(-2, (text:gsub('\n', ' '):gsub('(\\%a+) ([^%a%s])', '%1%2')))
  put('}' .. rest)
end
local function report(e) message('Error', type(e) == 'table' and e.tenkz or tostring(e), '{}') end
local function warn(text) message('Warning', text, '') end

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
--
--   proof   .changes    what the next step changes in the pictures to come
--           .kept       what every step leaves as it is                          (see change)
--           .pictures   { net =, left = }  the pictures in the row under way, and how far they
--                       begin to the left of their own origin
--           .rows       what stands where in the rows above it                     (see rows)
local MARK = luatexbase.registernumber 'tnmark'    -- of the box of a picture

-- how far the picture stands behind the left end of a box; nothing if there is none
local function find_picture(box)
  for n in node.traverse(box.head) do
    if n.list then
      local inner = node.has_attribute(n, MARK) and 0 or find_picture(n)
      if inner then
        if box.id ~= node.id 'hlist' then return inner end
        return inner + node.dimensions(box.glue_set, box.glue_sign, box.glue_order, box.head, n)
      end
    end
  end
end

local function start_proofs(T)
  local main, equations, proof
  function T.main_file(path) main = path end

  local function check(text)
    equations = equations or Source.equations(T.world, Source.load(main))
    return Check.proof(T.world, equations, text)
  end

  function T.proof(text)
    local ok, results, changes, kept = pcall(check, text)
    if not ok then warn('the proof is not checked: ' .. S.reason(results)) end
    proof = { changes = ok and changes or {}, kept = ok and kept or {}, pictures = {}, rows = {} }
    for k, r in ipairs(ok and results or {}) do if r.status == 'wrong' then
      warn(('step %d of the proof, by  %s , does not follow: %s'):format(k, r.reason, r.why))
    end end
  end

  -- the steps in displays, which TeX does not pass to Lua, at the end of the document
  function T.check_displays()
    local ok, report = pcall(function() return (Check.check(T, Source.load(main), true)) end)
    if not ok then return warn('the displays are not checked: ' .. S.reason(report)) end
    for _, proof in ipairs(report) do for _, r in ipairs(proof.steps) do if r.status == 'wrong' then
      warn(('the step in line %d, by  %s , does not follow: %s'):format(r.line, r.reason, r.why))
    end end end
  end

  -- what the next step changes in the next picture, inside a proof
  function T.next_change() return proof and table.remove(proof.changes, 1) end

  -- a picture that is in no other is drawn, with this code; it begins at x = left
  function T.drawn(net, _) if proof then table.insert(proof.pictures, { net = net }) end end
  function T.left(left)
    local p = proof and proof.pictures[#proof.pictures]
    if p then p.left = left / tex.dimen.tnem end
  end

  -- a row of the proof is typeset in a box
  function T.row(box)
    local row, p, start = {}, proof.pictures[1], find_picture(tex.box[box])
    if start and #proof.pictures == 1 then
      row.x = {}
      for _, n in ipairs(p.net.nodes) do
        if n.id then row.x[n.id] = start / tex.dimen.tnem - p.left + n.x end
      end
    end
    table.insert(proof.rows, row)
    proof.pictures = {}
  end

  -- all rows are typeset
  function T.shifts(key)
    local out = Rows.shifts(proof.rows, proof.kept)
    for k, x in ipairs(out) do out[k] = ('%.3f'):format(x) end
    local code = '\\tnshifts{' .. table.concat(out, ',') .. '}'
    save(key, code)
    put(code)
    proof = nil
  end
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
    if #stack == 0 then T.drawn(top.net, code) end
  end

  -- the open legs of the picture under way
  function T.signature()
    local top = stack[#stack]
    return top and top.net.signature or ''
  end

  T.save = write_saved
end

return Tex
