-- tenkz2: one compiler, used inside LuaLaTeX and from the command line (see tn.lua).
local here = debug.getinfo(1, 'S').source:match('^@(.*)tenkz2%.lua$') or ''
local loaded = {}
local function find(name, kind)             -- a file of a module: here, beside the paper, or where TeX looks
  name = 'tenkz2-' .. name .. '.' .. kind
  for _, path in ipairs { here .. name, name, kpse and kpse.find_file(name, kind) or nil } do
    local f = io.open(path); if f then f:close(); return path end
  end
end
function require_tenkz(name)
  if not loaded[name] then loaded[name] = dofile(find(name, 'lua')) or true end
  return loaded[name]
end
local S, W, N = require_tenkz 'syntax', require_tenkz 'world', require_tenkz 'net'
local Size, D = require_tenkz 'size', require_tenkz 'draw'
local T = { dir = here, world = W.new() }
local MODULES = { 'core', 'tn', 'circuit', 'code' }

-- ---------------------------------------------------------------- declarations
-- The same commands are executed by TeX and read from the source by the command line.
T.declare = {
  tntype = function(w, opt, name, legs, look) W.declare_type(w, S.trim(name), legs, look) end,
  tndeclare = function(w, opt, names, how) W.declare_names(w, S.trim(opt or ''), names, how) end,
  tnshape = function(w, opt, name, code) W.declare_shape(w, S.trim(name), opt, code) end,
  tnlayout = function(w, opt, name, how) w.layouts[S.trim(name)] = S.options(how) end,
  tntheme = function(w, opt, name, how)
    w.themes[S.trim(name)] = S.options(how)
    for _, o in ipairs(w.themes[S.trim(name)]) do if o.key == 'palette' then for _, c in ipairs(S.options(o.value)) do w.colours[c.key] = true end end end
  end,
  tnset = function(w, opt, how)
    for _, o in ipairs(S.options(how)) do
      if o.key == 'theme' then w.theme = o.value else w.options[#w.options + 1] = o end
    end
  end,
  -- the step of the compiler that belongs to a module, if it has one
  tnuse = function(w, opt, name)
    if find(name, 'lua') then require_tenkz(name) end
  end,
  tnvar = function(w, opt, names) for _, x in ipairs(S.list(names)) do w.variables[S.key(S.label(x))] = true end end,
}
-- arguments of each command:  o optional, m mandatory
T.arguments = { tntype = 'omme', tndeclare = 'omm', tnshape = 'omm', tnlayout = 'omm', tntheme = 'omm', tnset = 'om', tnvar = 'om', tnuse = 'om' }

-- a new world with the library and the declarations of a source text
local library = {}
function T.fresh(src)
  local C = require_tenkz 'check'
  local w = W.new()
  local function use(name)
    T.declare.tnuse(w, nil, name)
    if not library[name] then
      local f = io.open(find(name, 'tex') or S.fail('there is no module  %s', name))
      library[name] = f:read('a'):gsub('([^\\])%%[^\n]*', '%1'):gsub('^%%[^\n]*', ''); f:close()
    end
    C.declare(T, w, library[name])
  end
  for _, name in ipairs(MODULES) do use(name) end
  for list in src:gmatch('\\tnuse%s*{([^}]*)}') do for _, name in ipairs(S.list(list)) do use(name) end end
  C.declare(T, w, src)
  return w
end

-- ---------------------------------------------------------------- inside TeX
-- drawn code is kept under its key and written to \jobname.tn for other engines
local current, saved, order = nil, {}, {}
local function save(key, code)
  code = code:gsub('%%?\n', ' ')
  if not saved[key] then order[#order + 1] = key end
  saved[key] = code
end
function T.save(job)
  local f = io.open((status.output_directory and status.output_directory .. '/' or '') .. job:gsub('"', '') .. '.tn', 'w')
  if not f then return end
  f:write('% Pictures of ' .. job .. ', compiled by tenkz2.  Submit this file with the source.\n')
  for _, key in ipairs(order) do f:write('\\tnsaved{', key, '}{', saved[key], '}\n') end
  f:close()
end
local function put(s) tex.sprint(luatexbase.registernumber('catcodetable@latex'), (s:gsub('%%?\n', ' '))) end
local function report(e)
  local text = type(e) == 'table' and e.tenkz or tostring(e)
  put('\\PackageError{tenkz2}{' .. text:gsub('\\', '\\string\\'):gsub('[#%%]', '') .. '}{}')
end
function T.run(command, ...)
  local ok, e = pcall(T.declare[command], T.world, ...)
  if not ok then report(e) end
end
function T.palette(key)                    -- colours of the theme; only `reason' is used outside pictures
  local c = D.palette(T.world, T.world.theme)
  local code = '\\gdef\\tncolors{' .. c .. '}' .. (c:match('\\definecolor{reason}%b{}%b{}') or '')
  save(key, code); put(code)
end
-- first half: read the picture and ask TeX to set its labels in boxes
function T.read(options, body)
  local ok, e = pcall(function()
    local net = N.elaborate(T.world, options, body)
    current = { net = net, texts = Size.texts(net), sizes = {} }
    T.signature = net.signature
    local out = {}
    for i, t in ipairs(current.texts) do
      out[i] = '\\setbox\\tnbox\\hbox{$\\' .. (t.style == 'T' and 'textstyle' or 'scriptstyle') .. ' ' .. S.tex(t.text) .. '$}\\directlua{tenkz.size(' .. i .. ')}'
    end
    put(table.concat(out))
  end)
  if not ok then current = nil; report(e) end
end
function T.size(i)
  local b, t = tex.box['tnbox'], current.texts[i]
  local em = tex.dimen['tnem']
  current.sizes[t.style .. t.text] = { w = b.width / em, h = b.height / em, d = b.depth / em }
end
-- second half: lay out and draw
function T.finish(key)
  if not current then return end
  local ok, code = pcall(D.draw, current.net, current.sizes)
  if ok then save(key, code); put(code) else report(code) end
end
return T
