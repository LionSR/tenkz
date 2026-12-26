-- tenkz2, inside LuaLaTeX.
--
-- A picture is compiled in two halves, because only TeX can measure its texts: read() asks TeX to set
-- each of them in a box, size() takes the size of a box, and finish() hands the code to TeX.  A text may
-- hold a picture itself, so the pictures under way are a stack.
--
-- Drawn code is kept under its key and written to  \jobname.tn  for the other engines.
--
-- What tenkz2.sty calls are the functions of this module, as  tenkz.read ,  tenkz.size ...
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Declare = require_tenkz 'declare'
local N = require_tenkz 'net'
local Picture = require_tenkz 'picture'
local Source = require_tenkz 'source'
local Check = require_tenkz 'check'
local Change = require_tenkz 'change'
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
local function note(text) message('Info', text, '') end

-- ---------------------------------------------------------------- pictures already drawn
local saved, order = {}, {}
local function save(key, code)
  if not saved[key] then order[#order + 1] = key end
  saved[key] = code:gsub('%%?\n%s*', '\n')
end

-- how many pictures there are to be saved
function Tex.count_saved() return #order end

-- Gives TeX the k-th of them as it stands in the file, or for 0 what stands in front.  Its lines are
-- kept, since pdfTeX reads none that is longer than 200000 characters.
function Tex.write_saved(k)
  local key = order[k]
  tex.sprint(-2, k == 0 and '% Pictures compiled by tenkz2.  Submit this file with the source.'
                 or '\\tnsaved{' .. key .. '}{' .. saved[key] .. '}')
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

local world = Declare.empty()                      -- what the document has declared so far
world.is_tikz = is_tikz

-- ---------------------------------------------------------------- proofs
-- Proofs are checked while they are typeset, against the labelled equations of the whole
-- document, which are read from its main file.
--
--   proof   .changes    what the next step changes in the pictures to come
--           .kept       what every step leaves as it is                          (see change)
--           .pictures   { picture =, left = }  the pictures in the row under way, and how far they
--                       begin to the left of their own origin
--           .rows       what stands where in the rows above it                     (see rows)
local MARK = luatexbase.registernumber 'tnmark'    -- of the box of a picture
local start, main                -- { path of the main file, the world when the document begins };  its source
local equations, proof           -- its equations, and the proof under way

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

-- the document begins, in this file; before it packages may have declared something, too
function Tex.main_file(path) start = { path, W.copy(world) } end

-- the source of the document, which is read when it is needed first
local function document()
  main = main or Source.open(table.unpack(start))
  return main
end

local function check(text)
  equations = equations or document():equations()
  return Check.proof(world, equations, text)
end

-- what is to be said about a step
local function say(place, step)
  if step.status == 'wrong' then
    warn(('%s, by  %s , does not follow: %s'):format(place, step.reason, step.why))
  elseif step.status == 'unchecked' then
    note(('%s, by  %s , is not checked: %s'):format(place, step.reason, step.why))
  end
end

-- a proof with this text begins
function Tex.proof(text)
  local ok, results, changes, kept = pcall(check, text)
  if not ok then warn('the proof is not checked: ' .. S.reason(results)) end
  proof = { changes = ok and changes or {}, kept = ok and kept or {}, pictures = {}, rows = {} }
  for k, step in ipairs(ok and results or {}) do say(('step %d of the proof'):format(k), step) end
end

-- the steps in displays, which TeX does not pass to Lua, at the end of the document
function Tex.check_displays()
  local ok, report = pcall(function() return (Check.check(document(), true)) end)
  if not ok then return warn('the displays are not checked: ' .. S.reason(report)) end
  for _, checked in ipairs(report) do
    for _, step in ipairs(checked.steps) do say('the step in line ' .. step.line, step) end
  end
end

-- the picture that was drawn last begins at x = left
function Tex.left(left)
  local p = proof and proof.pictures[#proof.pictures]
  if p then p.left = left / tex.dimen.tnem end
end

-- a row of the proof is typeset in a box
function Tex.row(box)
  local row, p, start = {}, proof.pictures[1], find_picture(tex.box[box])
  if start and #proof.pictures == 1 then
    row.x = {}
    for id, x in pairs(p.picture:places()) do row.x[id] = start / tex.dimen.tnem - p.left + x end
  end
  table.insert(proof.rows, row)
  proof.pictures = {}
end

-- all rows are typeset
function Tex.shifts(key)
  local out = Change.shifts(proof.rows, proof.kept)
  for k, x in ipairs(out) do out[k] = ('%.3f'):format(x) end
  local code = '\\tnshifts{' .. table.concat(out, ',') .. '}'
  save(key, code)
  put(code)
  proof = nil
end

-- ---------------------------------------------------------------- declarations
-- a command of declaration with its arguments, see declare
function Tex.run(command, ...)
  local ok, e = pcall(Declare.run, world, command, ...)
  if not ok then report(e) end
end

-- the colours of the theme; only `reason' is used outside of pictures
function Tex.palette(key)
  local colours = Picture.palette(world, world.theme)
  local reason = colours:match '\\definecolor{reason}%b{}%b{}' or ''
  local code = '\\gdef\\tncolors{' .. colours .. '}' .. reason
  save(key, code)
  put(code)
end

-- ---------------------------------------------------------------- pictures
local stack = {}                                   -- { net =, picture = } ; false for one with an error
local listeners = {}
-- f(code)  is called with every picture that is in no other
function Tex.listen(f) listeners[#listeners + 1] = f end

-- a picture begins
function Tex.read(command, options, body)
  local change = #stack == 0 and proof and table.remove(proof.changes, 1)
  local ok, e = pcall(function()
    local net = N.elaborate { command = command, opt = options, body = body, world = world }
    for _, doubt in ipairs(net.doubts) do warn(doubt) end
    local picture = Picture.new(net, change and Change.remarks(net, change))
    stack[#stack + 1] = { net = net, picture = picture }
    for i, t in ipairs(picture.texts) do
      local style = t.style == 'T' and '\\textstyle ' or '\\scriptstyle '
      put('\\setbox\\tnbox\\hbox{\\tnlabels$' .. style .. S.tex(t.text) .. '$}')
      put('\\directlua{tenkz.size(' .. i .. ')}')
    end
  end)
  if ok then return end
  stack[#stack + 1] = false
  report(e)
end

-- the i-th text of the picture is in its box
function Tex.size(i)
  local box, em = tex.box.tnbox, tex.dimen.tnem
  stack[#stack].picture:measured(i, box.width / em, box.height / em, box.depth / em)
end

-- all texts are measured: draw it
function Tex.finish(key)
  local top = table.remove(stack)
  if not top then return end
  local ok, code = pcall(top.picture.code, top.picture)
  if not ok then return report(code) end
  save(key, code)
  put(code)
  if #stack > 0 then return end
  if proof then table.insert(proof.pictures, { picture = top.picture }) end
  for _, f in ipairs(listeners) do f(code) end
end

-- the open legs of the picture under way
function Tex.signature()
  local top = stack[#stack]
  return top and top.net.signature or ''
end

return Tex
