-- tenkz2, SVG: every picture of a document as an image for a page or a notebook, with a description for
-- those who do not see it.
local S = require_tenkz 'syntax'
local Press = require_tenkz 'press'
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

-- ---------------------------------------------------------------- images
local function escape(text)
  return (text:gsub('[&<>"]', { ['&'] = '&amp;', ['<'] = '&lt;', ['>'] = '&gt;', ['"'] = '&quot;' }))
end

-- the images of some sources, which  told[k]  describes; for  src  and  here  see press
function Svg.render(sources, told, src, here)
  return Press.run(sources, src, here, function(folder, why)
    local out = {}
    for k in ipairs(sources) do
      Press.shell(('cd %s && pdftocairo -svg -f %d -l %d p.pdf %d.svg'):format(Press.quote(folder), k, k, k))
      local image = Press.read(folder .. '/' .. k .. '.svg') or S.fail('no image: %s', why)
      out[k] = image:gsub('<svg [^>]*>', function(tag)
        return tag:sub(1, -2) .. ' role="img">\n<desc>' .. escape(told[k]) .. '</desc>'
      end, 1)
    end
    return out
  end)
end

return Svg
