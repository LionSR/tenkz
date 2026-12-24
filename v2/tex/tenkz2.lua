-- tenkz2: one compiler, used inside LuaLaTeX (tenkz2-tex.lua) and from the command line (tn.lua).
local here = debug.getinfo(1, 'S').source:match '^@(.*)tenkz2%.lua$' or ''

-- ---------------------------------------------------------------- files of a module
-- The parts of the compiler are folders.  What they do, and through which files they are used, says
-- tests/layers.py .
local PARTS = { '', 'base/', 'language/', 'network/', 'picture/', 'modules/', 'proof/', 'exchange/' }

-- beside the compiler, in one of its parts, beside the paper, or where TeX looks
local function find(name, kind)
  name = 'tenkz2-' .. name .. '.' .. kind
  local places = {}
  for i, part in ipairs(PARTS) do places[i] = here .. part .. name end
  table.insert(places, name)
  table.insert(places, kpse and kpse.find_file(name, kind) or nil)
  for _, path in ipairs(places) do
    local f = io.open(path)
    if f then
      f:close()
      return path
    end
  end
end

local loaded = {}
function require_tenkz(name)
  if not loaded[name] then loaded[name] = dofile(find(name, 'lua')) or true end
  return loaded[name]
end

local S = require_tenkz 'syntax'
local W = require_tenkz 'world'
local Theme = require_tenkz 'theme'
local T = { dir = here }

-- ---------------------------------------------------------------- declarations
-- The same commands are executed by TeX and read from the source by the command line.
local function set(w, how)
  for _, o in ipairs(S.options(how)) do
    if o.key ~= 'theme' then w.options[#w.options + 1] = o
    elseif Theme.find(w, o.value) then w.theme = o.value end
  end
end

T.declare = {
  tntype = function(w, _, name, legs, look) W.declare_type(w, S.trim(name), legs, look) end,
  tndeclare = function(w, scope, names, how) W.declare_names(w, S.trim(scope or ''), names, how) end,
  tnshape = function(w, size, name, code) W.declare_shape(w, S.trim(name), size, code) end,
  tnlayout = function(w, _, name, how) w.layouts[S.trim(name)] = S.options(how) end,
  tntheme = function(w, _, name, how) Theme.declare(w, S.trim(name), how) end,
  tnset = function(w, _, how) set(w, how) end,
  -- \tndefine{\name}[2]{...};  TeX doubles every # when it hands the text over
  tndefine = function(w, name, count, body)
    w.words[S.trim(name)] = { count = tonumber(count or 0) or 0, body = body:gsub('##', '#') .. '' }
  end,
  tnvar = function(w, _, names)
    for _, x in ipairs(S.list(names)) do w.variables[S.key(S.label(x))] = true end
  end,
  tnlanguage = function(w, _, command, name) w.languages[S.trim(command)] = S.trim(name) end,
  -- the step of the compiler that belongs to a module, if it has one
  tnuse = function(_, _, name)
    if find(name, 'lua') then require_tenkz(name) end
  end,
}
-- arguments of each command:  o optional, m mandatory, e a mandatory one that may be empty
T.arguments = {
  tntype = 'omme', tndeclare = 'omm', tnshape = 'omm', tnlayout = 'omm', tntheme = 'omm',
  tnset = 'om', tnvar = 'om', tnuse = 'om', tndefine = 'mom',
  tnlanguage = 'omm',
}

-- ---------------------------------------------------------------- the world of a source text
local library = {}
-- a file of TeX without its comments
local function source_of(path)
  local f = io.open(path)
  local text = f:read('a'):gsub('([^\\])%%[^\n]*', '%1'):gsub('^%%[^\n]*', '')
  f:close()
  return text
end
local function vocabulary(name)
  library[name] = library[name] or source_of(find(name, 'tex') or S.fail('there is no module  %s', name))
  return library[name]
end

-- The modules a document loads: the core and tensor networks always; then those that it names,
-- \usepackage[circuit]{tenkz2} , or without options all in the list that tenkz2.sty begins with.
local everything
local function all_modules()
  everything = everything or S.list(source_of(here .. 'tenkz2.sty'):match '\\tnmodules%s*{(.-)}')
  return everything
end
local function modules(src)
  local chosen = src:match '\\usepackage%s*(%b[])%s*{tenkz2}'
  return { 'core', 'tn', table.unpack(chosen and S.list(chosen:sub(2, -2)) or all_modules()) }
end

-- What a world knows of files: the themes that have one, beside the compiler or beside the paper, and
-- the types of the modules that are not loaded.
local function sheets()
  local names = {}
  for _, dir in ipairs { here ~= '' and here or '.', '.' } do for file in lfs.dir(dir) do
    names[file:match '^tenkz2%-theme%-(.+)%.tex$' or ''] = true
  end end
  names[''] = nil
  return names
end
local function elsewhere(type)
  for _, name in ipairs(all_modules()) do
    if vocabulary(name):find('\\tntype%s*{' .. type .. '}') then return true end
  end
end
local function new_world()
  local w = W.new()
  w.sheets, w.elsewhere = sheets, elsewhere
  return w
end

-- a new world with the library and the declarations of the text
function T.fresh(src)
  local Source = require_tenkz 'source'
  local w = new_world()
  local function use(name)
    T.declare.tnuse(w, nil, name)
    Source.declare(T, w, vocabulary(name))
  end
  function w.sheet(name) if find('theme-' .. name, 'tex') then use('theme-' .. name) end end
  for _, name in ipairs(modules(src)) do use(name) end
  for list in src:gmatch '\\tnuse%s*{([^}]*)}' do
    for _, name in ipairs(S.list(list)) do use(name) end
  end
  Source.declare(T, w, src)
  return w
end

T.world = new_world()
return T
