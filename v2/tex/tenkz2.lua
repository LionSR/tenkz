-- tenkz2: one compiler, used inside LuaLaTeX (tenkz2-tex.lua) and from the command line (tn.lua).
local here = debug.getinfo(1, 'S').source:match '^@(.*)tenkz2%.lua$' or ''

-- ---------------------------------------------------------------- files of a module
-- beside the compiler, beside the paper, or where TeX looks
local function find(name, kind)
  name = 'tenkz2-' .. name .. '.' .. kind
  for _, path in ipairs { here .. name, name, kpse and kpse.find_file(name, kind) or nil } do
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
local T = { dir = here, world = W.new() }

-- ---------------------------------------------------------------- declarations
-- The same commands are executed by TeX and read from the source by the command line.
local function theme(w, name, how)
  local options = S.options(how)
  w.themes[name] = options
  for _, o in ipairs(options) do
    if o.key == 'palette' then
      for _, c in ipairs(S.options(o.value)) do w.colours[c.key] = true end
    end
  end
end

local function set(w, how)
  for _, o in ipairs(S.options(how)) do
    if o.key == 'theme' then w.theme = o.value else w.options[#w.options + 1] = o end
  end
end

T.declare = {
  tntype = function(w, _, name, legs, look) W.declare_type(w, S.trim(name), legs, look) end,
  tndeclare = function(w, scope, names, how) W.declare_names(w, S.trim(scope or ''), names, how) end,
  tnshape = function(w, size, name, code) W.declare_shape(w, S.trim(name), size, code) end,
  tnlayout = function(w, _, name, how) w.layouts[S.trim(name)] = S.options(how) end,
  tntheme = function(w, _, name, how) theme(w, S.trim(name), how) end,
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
local function vocabulary(name)
  if not library[name] then
    local f = io.open(find(name, 'tex') or S.fail('there is no module  %s', name))
    library[name] = f:read('a'):gsub('([^\\])%%[^\n]*', '%1'):gsub('^%%[^\n]*', '')
    f:close()
  end
  return library[name]
end

-- The modules a document loads:  \usepackage[circuit]{tenkz2}  the core and circuits,  without
-- options all of them.
local ALWAYS, MORE = { 'core', 'tn' }, { 'braid', 'tree', 'diagram', 'circuit', 'code' }
local function modules(src)
  local chosen = src:match '\\usepackage%s*(%b[])%s*{tenkz2}'
  local list = table.move(ALWAYS, 1, #ALWAYS, 1, {})
  return table.move(chosen and S.list(chosen:sub(2, -2)) or MORE, 1, #MORE, #list + 1, list)
end

-- a new world with the library and the declarations of the text
function T.fresh(src)
  local Source = require_tenkz 'source'
  local w = W.new()
  local function use(name)
    T.declare.tnuse(w, nil, name)
    Source.declare(T, w, vocabulary(name))
  end
  for _, name in ipairs(modules(src)) do use(name) end
  for list in src:gmatch '\\tnuse%s*{([^}]*)}' do
    for _, name in ipairs(S.list(list)) do use(name) end
  end
  Source.declare(T, w, src)
  return w
end

return T
