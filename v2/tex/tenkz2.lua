-- tenkz2: one compiler, used inside LuaLaTeX (tenkz2-tex.lua) and from the command line (tn.lua).
--
-- Whoever opens this file says where it is, for new versions of LuaTeX let no file ask that:
--     local path = 'tex/tenkz2.lua'
--     loadfile(path)(path)
-- It finds the others.  require_tenkz 'NAME'  is what the file  tenkz2-NAME.lua  returns, and
-- require_tenkz 'files'  is this:
--
--   .here                the folder of the compiler
--   .find(name, kind)    the path of  tenkz2-NAME.KIND : beside the compiler, in one of its parts, beside the
--                        paper, or where TeX looks
--   .themes()            the names of the themes that have a file
local Files = { here = (...):match '^(.*)tenkz2%.lua$' }

-- texlua does not say itself for which program it looks for files
if not pcall(kpse.find_file, 'tenkz2.lua') then kpse.set_program_name(arg[-1], 'lualatex') end

-- The parts of the compiler are folders.  What they do, and through which files they are used, says
-- tests/layers.py .
local PARTS = { '', 'base/', 'language/', 'network/', 'picture/', 'modules/', 'proof/', 'exchange/' }

function Files.find(name, kind)
  name = 'tenkz2-' .. name .. '.' .. kind
  local places = {}
  for i, part in ipairs(PARTS) do places[i] = Files.here .. part .. name end
  table.insert(places, name)
  table.insert(places, kpse.find_file(name, kind))
  for _, path in ipairs(places) do
    local f = io.open(path)
    if f then
      f:close()
      return path
    end
  end
end

function Files.themes()
  local names = {}
  for _, folder in ipairs { Files.here ~= '' and Files.here or '.', '.' } do for file in lfs.dir(folder) do
    names[file:match '^tenkz2%-theme%-(.+)%.tex$' or ''] = true
  end end
  names[''] = nil
  return names
end

local loaded = { files = Files }
function require_tenkz(name)
  if not loaded[name] then loaded[name] = dofile(Files.find(name, 'lua')) or true end
  return loaded[name]
end
