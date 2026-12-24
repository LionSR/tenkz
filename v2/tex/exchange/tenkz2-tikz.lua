-- tenkz2, TikZ: every picture of a document as TikZ code, in a document that needs amsmath and tikz and
-- nothing of tenkz2, for any TeX and for those who want to go on by hand.
local S = require_tenkz 'syntax'
local Files = require_tenkz 'files'
local Press = require_tenkz 'press'
local Tikz = {}

-- In TeX: the code of picture k goes to the file k.code, and to the file  shapes  the colours and the shapes
-- of all, which are macros.
local FIRST = [[\directlua{require_tenkz("tikz").start(tenkz.listen)}]]

local function write(name, text)
  local f = io.open(name, 'w')
  f:write(text)
  f:close()
end

-- Runs inside of LuaLaTeX: keep the code of every picture, and what its shapes and colours are.
function Tikz.start(listen)
  local count, shapes = 0, {}
  listen(function(code)
    count = count + 1
    write(count .. '.code', code)
    for name in code:gmatch '\\tnshapeat%s*%b[]{(.-)}' do shapes[name] = true end
    local out = { '\\def\\tncolors{' .. token.get_macro 'tncolors' .. '}\n' }
    for _, name in ipairs(S.sorted(shapes)) do
      local macro = 'tnshape@' .. name
      local body = token.get_macro(macro) or ''
      out[#out + 1] = ('\\expandafter\\def\\csname %s\\endcsname{%s}\n'):format(macro, body)
    end
    write('shapes', table.concat(out))
  end)
end

-- one stroke on a line
local function lines(code)
  return (code:gsub('%s*(\\tn%a+%s*%[)', '\n  %1'):gsub('%s*\\end{tnpicture}', '\n\\end{tnpicture}'))
end

-- for  source  see press
function Tikz.render(pictures, source)
  local strokes = Press.read(Files.find('strokes', 'tex')):gsub('\\endinput%s*$', '')
  return Press.run(pictures, source, function(folder, why)
    local out = { '\\documentclass{article}\n\\usepackage{amsmath,tikz}\n', strokes,
      Press.read(folder .. '/shapes') or S.fail('no picture: %s', why), '\\begin{document}\n' }
    for k in ipairs(pictures) do
      local code = Press.read(folder .. '/' .. k .. '.code') or S.fail('no picture: %s', why)
      if code:find '\\tn[%s%[{]' then S.fail('picture %d has a picture in a label', k) end
      out[#out + 1] = '\\[\n' .. lines(code) .. '\n\\]\n'
    end
    out[#out + 1] = '\\end{document}\n'
    return table.concat(out)
  end, FIRST)
end

return Tikz
