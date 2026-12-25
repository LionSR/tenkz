-- tenkz2, declarations: what the commands \tntype, \tnset ... do to a world, and the files that hold them.
--
-- TeX runs each of them where it stands, and the command line reads them from the text of a document.  A
-- module is a file  tenkz2-NAME.tex  of declarations, and with a  tenkz2-NAME.lua  a step of the compiler; a
-- theme is a file  tenkz2-theme-NAME.tex .
local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Theme = require_tenkz 'theme'
local Files = require_tenkz 'files'
local Declare = {}

-- ---------------------------------------------------------------- the commands
local function set(w, how)
  for _, o in ipairs(S.options(how)) do
    if o.key ~= 'theme' then w.options[#w.options + 1] = o
    elseif Theme.find(w, o.value) then w.theme = o.value end
  end
end

-- Every command with the form of its arguments, see syntax, and what it does with them.
local COMMANDS = {
  tntype = { 'omme', function(w, _, name, legs, look) W.declare_type(w, S.trim(name), legs, look) end },
  tndeclare = { 'omm', function(w, scope, names, how)
    W.declare_names(w, S.trim(scope or ''), names, how)
  end },
  tnshape = { 'omm', function(w, size, name, code) W.declare_shape(w, S.trim(name), size, code) end },
  tnlayout = { 'omm', function(w, _, name, how) w.layouts[S.trim(name)] = S.options(how) end },
  tntheme = { 'omm', function(w, _, name, how) Theme.declare(w, S.trim(name), how) end },
  tnset = { 'om', function(w, _, how) set(w, how) end },
  -- \tndefine{\name}[2]{...};  TeX doubles every # when it hands the text over
  tndefine = { 'mom', function(w, name, count, body)
    w.words[S.trim(name)] = { count = tonumber(count or 0) or 0, body = body:gsub('##', '#') .. '' }
  end },
  tnvar = { 'om', function(w, _, names)
    for _, x in ipairs(S.list(names)) do w.variables[S.key(S.label(x))] = true end
  end },
  tnlanguage = { 'omm', function(w, _, command, name) w.languages[S.trim(command)] = S.trim(name) end },
  tnuse = { 'om', function(_, _, name)
    if Files.find(name, 'lua') then require_tenkz(name) end
  end },
}

-- Runs one of them, with its arguments in order; an optional one that is not there is nil.
function Declare.run(w, command, ...) COMMANDS[command][2](w, ...) end

-- All that stand in a text, in order:  .name  .args[1] ... .args[.count]  .text  and the place  .behind  it.
-- One in the body of a macro, with #1 , says nothing before it is used.
function Declare.list(text)
  local out, i = {}, 1
  while true do
    local first, last, name = text:find('\\(tn%a+)', i)
    if not last then return out end
    i = last + 1
    local form = COMMANDS[name] and COMMANDS[name][1]
    if form then
      local args, behind = S.arguments(text, i, form)
      if args then
        local waits = name ~= 'tndefine' and table.concat(args, ' ', 2, #form):find '#%d'
        if not waits then
          out[#out + 1] = { name = name, args = args, count = #form, behind = behind,
                            text = S.trim(text:sub(first, behind - 1)) }
        end
        i = behind
      end
    end
  end
end

-- ---------------------------------------------------------------- the files
local library = {}
-- the text of a module or a theme without its comments
local function vocabulary(name)
  if library[name] then return library[name] end
  local f = io.open(Files.find(name, 'tex') or S.fail('there is no module  %s', name))
  library[name] = f:read('a'):gsub('([^\\])%%[^\n]*', '%1'):gsub('^%%[^\n]*', '')
  f:close()
  return library[name]
end

-- all modules, in the list that tenkz2.sty begins with
local everything
local function all_modules()
  if everything then return everything end
  local f = io.open(Files.here .. 'tenkz2.sty')
  everything = S.list(f:read('a'):match '\\tnmodules%s*{(.-)}')
  f:close()
  return everything
end

-- The modules a document loads: the core and tensor networks always; then those that it names,
-- \usepackage[circuit]{tenkz2} , or without options all.
local function modules(text)
  local chosen = text:match '\\usepackage%s*(%b[])%s*{tenkz2}'
  return { 'core', 'tn', table.unpack(chosen and S.list(chosen:sub(2, -2)) or all_modules()) }
end

-- ---------------------------------------------------------------- worlds
local use
-- Declares it in a world, one of  Declare.list ; a module is read with all that it declares.
local function perform(w, d)
  if d.name ~= 'tnuse' then return Declare.run(w, d.name, table.unpack(d.args, 1, d.count)) end
  for _, name in ipairs(S.list(d.args[2])) do use(w, name) end
end

-- read a module or a theme, once
function use(w, name)
  if w.used[name] then return end
  w.used[name] = true
  Declare.run(w, 'tnuse', nil, name)
  for _, d in ipairs(Declare.list(vocabulary(name))) do perform(w, d) end
end

-- the types of the modules that are not loaded
local function elsewhere(type)
  for _, name in ipairs(all_modules()) do
    if vocabulary(name):find('\\tntype%s*{' .. type .. '}') then return true end
  end
end

-- read the sheet of a theme into a world, if there is one
local function sheet(w, name)
  if Files.find('theme-' .. name, 'tex') then use(w, 'theme-' .. name) end
end

-- a world without any declaration, which TeX fills
function Declare.empty()
  local w = W.new()
  w.sheet, w.sheets, w.elsewhere = sheet, Files.themes, elsewhere
  return w
end

-- the world in which a document with this text begins, whose files are in this folder: the library
function Declare.library(text, folder)
  local w = Declare.empty()
  w.folder = folder
  for _, name in ipairs(modules(text)) do use(w, name) end
  return w
end

-- the world behind one more declaration of the document
function Declare.after(w, d)
  local out = W.copy(w)
  perform(out, d)
  out.said[#out.said + 1] = d.text
  return out
end

-- the world of a document at its end
function Declare.world(text)
  local w = Declare.library(text, '')
  for _, d in ipairs(Declare.list(text)) do w = Declare.after(w, d) end
  return w
end

return Declare
