-- tenkz2, press: TeX sets some pictures, one on each page, and somebody takes what came out.  Only TeX knows
-- how large a text is, so everything that needs a drawn picture outside of a document goes through here.
local Files = require_tenkz 'files'
local Press = {}

local PAGE = [[
\begingroup \setbox0\hbox{$\displaystyle %s $}
  \pagewidth=\dimexpr\wd0+2bp \pageheight=\dimexpr\ht0+\dp0+2bp
  \hoffset=\dimexpr-1in+1bp \voffset=\hoffset \shipout\box0 \endgroup
]]

-- what a source says before its pictures
local function preamble(source)
  return source and source.text:match '^(.-)\\begin%s*{document}'
    or '\\documentclass{article}\n\\usepackage{tenkz2}\n'
end

-- a path as a word of the shell
function Press.quote(path) return "'" .. path:gsub("'", "'\\''") .. "'" end
local quote = Press.quote

-- run a command; did it go well?
function Press.shell(command)
  local ok = os.execute(command .. ' >/dev/null 2>&1')
  return ok == true or ok == 0
end

-- the text of a file; nothing if there is none
function Press.read(path)
  local f = io.open(path)
  if not f then return nil end
  local text = f:read 'a'
  f:close()
  return text
end

local function absolute(path) return path:match '^/' and path or lfs.currentdir() .. '/' .. path end

-- What  take(folder, why)  makes of the folder with  p.pdf ;  why  is the first error of TeX, if any.
--   source   that the pictures are from, for its preamble, if there is one
--   first    code before the first page
function Press.run(pictures, source, take, first)
  local folder = os.tmpname()
  os.remove(folder)
  lfs.mkdir(folder)
  local f = io.open(folder .. '/p.tex', 'w')
  f:write(preamble(source), '\\begin{document}\n', first or '')
  for _, s in ipairs(pictures) do f:write((PAGE:gsub('%%s', function() return s end))) end
  f:write '\\end{document}\n'
  f:close()
  local here = quote(absolute(Files.here))
  Press.shell(('cd %s && TEXINPUTS=%s:%s: LUAINPUTS=%s: lualatex -interaction=nonstopmode p.tex')
    :format(quote(folder), here, quote(lfs.currentdir()), here))
  local log = Press.read(folder .. '/p.log')
  local ok, out = pcall(take, folder, log and log:match '\n! ([^\n]*)' or 'TeX made no pages')
  for name in lfs.dir(folder) do os.remove(folder .. '/' .. name) end
  lfs.rmdir(folder)
  if not ok then error(out, 0) end
  return out
end

return Press
