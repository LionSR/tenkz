-- tenkz2, SVG: every picture of a document as an image for a page or a notebook, with a description for
-- those who do not see it.  TeX sets the pictures, one on each page, and pdftocairo converts them.
local S = require_tenkz 'syntax'
local Program = require_tenkz 'program'
local Format = require_tenkz 'format'
local Svg = {}

-- ---------------------------------------------------------------- words
local function list(words) return table.concat(words, ', ') end

local function tell_gate(op, qubits)
  local function names(on)
    local out = {}
    for k, q in ipairs(on) do out[k] = qubits[q] end
    return list(out)
  end
  local text = op.gate .. (op.pauli and ' ' .. (op.minus and '-' or '') .. op.pauli or '')
    .. (#op.args > 0 and '(' .. list(op.args) .. ')' or '') .. ' on ' .. names(op.on)
  if #op.controls > 0 then text = text .. ' if ' .. names(op.controls) .. ' = 1' end
  if #op.open > 0 then text = text .. ' if ' .. names(op.open) .. ' = 0' end
  if op.when then text = text .. ' if ' .. table.concat(op.when, ' + ') .. ' = 1' end
  return text
end

-- what a network is, in words
function Svg.tell(network)
  local out, program = {}, Format.program(network)
  if program then
    for _, op in ipairs(program) do
      if op.gate ~= 'barrier' then out[#out + 1] = tell_gate(op, program.qubits) end
    end
    return ('Quantum circuit on %s: %s.'):format(list(program.qubits), table.concat(out, '; '))
  end
  for v, t in ipairs(network.tensors) do
    out[v] = ('%d %s%s'):format(v, t.conjugate and 'conjugate of ' or '', t.label)
  end
  local wires = {}
  for k, wire in ipairs(network.wires) do wires[k] = wire[1] .. ' to ' .. wire[2] end
  return ('Tensor network. Tensors: %s. Wires: %s.'):format(list(out), list(wires))
end

-- ---------------------------------------------------------------- TeX
local PAGE = [[
\begingroup \setbox0\hbox{$\displaystyle %s $}
  \pagewidth=\dimexpr\wd0+2bp \pageheight=\dimexpr\ht0+\dp0+2bp
  \hoffset=\dimexpr-1in+1bp \voffset=\hoffset \shipout\box0 \endgroup
]]

-- what a document says before its pictures: its preamble, or the declarations in a piece of source
local function preamble(src)
  local own = src:match '^(.-)\\begin%s*{document}'
  if own then return own end
  return '\\documentclass{article}\n\\usepackage{tenkz2}\n'
end

local function run(command)
  local ok = os.execute(command .. ' >/dev/null 2>&1')
  return ok == true or ok == 0
end

local function quote(path) return "'" .. path:gsub("'", "'\\''") .. "'" end

local function escape(text)
  return (text:gsub('[&<>"]', { ['&'] = '&amp;', ['<'] = '&lt;', ['>'] = '&gt;', ['"'] = '&quot;' }))
end

local function read_file(path)
  local f = io.open(path)
  if not f then return nil end
  local text = f:read 'a'
  f:close()
  return text
end

-- the first error in the log of a run of TeX
local function first_error(log) return log and log:match '\n! ([^\n]*)' or 'TeX made no pages' end

-- The images of some sources, which  told[k]  describes.  src  is the document that they are from,  here  the
-- folder of the compiler.
function Svg.render(sources, told, src, here)
  local folder = os.tmpname()
  os.remove(folder)
  lfs.mkdir(folder)
  local f = io.open(folder .. '/p.tex', 'w')
  f:write(preamble(src or ''), '\\begin{document}\n')
  for _, s in ipairs(sources) do f:write((PAGE:gsub('%%s', function() return s end))) end
  f:write '\\end{document}\n'
  f:close()
  local paths = ('TEXINPUTS=%s:%s:'):format(quote(here), quote(lfs.currentdir()))
  run(('cd %s && %s LUAINPUTS=%s: lualatex -interaction=nonstopmode p.tex')
    :format(quote(folder), paths, quote(here)))
  local out, why = {}, first_error(read_file(folder .. '/p.log'))
  for k in ipairs(sources) do
    run(('cd %s && pdftocairo -svg -f %d -l %d p.pdf %d.svg'):format(quote(folder), k, k, k))
    local image = read_file(folder .. '/' .. k .. '.svg')
    out[k] = image and image:gsub('<svg [^>]*>', function(tag)
      return tag:sub(1, -2) .. ' role="img">\n<desc>' .. escape(told[k]) .. '</desc>'
    end, 1)
  end
  for name in lfs.dir(folder) do os.remove(folder .. '/' .. name) end
  lfs.rmdir(folder)
  if #out < #sources then S.fail('no image: %s', why) end
  return out
end

return Svg
