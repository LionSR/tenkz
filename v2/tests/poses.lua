-- How a tensor turns depends neither on the number of columns, nor on dots, nor on the order of the rows.
--   texlua tests/poses.lua
local samples = dofile 'tests/samples.lua'
local N, S, Declare = require_tenkz 'net', require_tenkz 'syntax', require_tenkz 'declare'
local bad = 0

local function complain(...)
  bad = bad + 1
  print(('poses: ' .. ...):format(select(2, ...)))
end

-- the tensors of a network with the words of their legs, without the dots
local function legs(net)
  local out = {}
  for _, n in ipairs(net.nodes) do if not n.dots then
    local words = {}
    for i, l in ipairs(n.legs) do words[i] = l.word or '?' end
    table.sort(words)
    out[#out + 1] = n.text .. '(' .. table.concat(words, ' ') .. ')'
  end end
  return table.concat(out, ' ')
end

-- What stands for the dots of a sample turns as what is drawn beside them.
local dotted = 0
for title, pictures in samples() do for _, picture in ipairs(pictures) do
  local meant, net = S.has_dots(picture.body), nil
  if meant then meant, net = pcall(N.elaborate, picture, 0) end
  if meant then
    dotted = dotted + 1
    local drawn, copied = legs(N.elaborate(picture)), legs(net)
    if drawn ~= copied then complain('%s\n  drawn as  %s\n  meant as  %s', title, drawn, copied) end
  end
end end
if dotted < 25 then complain('there are only %d samples with dots', dotted) end

-- A matrix above, below or between tensors that have a leg for it stands on this leg.
local WORLD = Declare.world [[\tndeclare{A}{mps}\tndeclare{T}{mpo}\tndeclare{u}{gate}\tndeclare{V}{matrix}]]
local ROW = { '%s', '%s & %s', '%s & %s & %s', '%s & \\cdots & %s' }
local function picture(rows, row, opt)
  local body = {}
  for i, name in ipairs(rows) do body[i] = row:gsub('%%s', name) end
  return N.elaborate { world = WORLD, command = '\\tn', opt = opt, body = table.concat(body, ' \\\\ ') }
end
for _, rows in ipairs { { 'A', 'V' }, { 'V', 'A' }, { 'T', 'V' }, { 'V', 'T' }, { 'u', 'V' }, { 'V', 'u' },
                        { 'A', 'V', 'A' }, { 'A', 'V', 'V', 'A' }, { 'V', 'V', 'T' } } do
  for _, row in ipairs(ROW) do for _, opt in ipairs { '', 'trace' } do
    local net = picture(rows, row, opt)
    for _, n in ipairs(net.nodes) do
      if n.text == 'V' and n.legs[1].dir[3] == 0 then
        complain('V lies in  %s  with rows  %s  [%s]', table.concat(rows, ' \\\\ '), row, opt)
      end
    end
  end end
end
-- With nothing at the ends of its column it lies in its row.
for _, rows in ipairs { { 'V' }, { 'V', 'V' }, { 'A : up', 'V' } } do for i = 2, #ROW do
  for _, n in ipairs(picture(rows, ROW[i], '').nodes) do
    if n.text == 'V' and n.legs[1].dir[1] == 0 then
      complain('V stands in  %s  with rows  %s', table.concat(rows, ' \\\\ '), ROW[i])
    end
  end
end end

-- A block has a leg wherever a neighbour points at it, unless the cell says  none .
for cell, count in pairs { ['L : block'] = 1, ['L : block, up=none'] = 0, ['\\bullet : up, down, up=none'] = 1 } do
  local below = picture({ 'A : down', cell }, '%s', '').nodes[2]
  if #below.legs ~= count then complain('%s  has %d legs', cell, #below.legs) end
end

print(('poses: %d samples with dots, %d mistakes'):format(dotted, bad))
os.exit(bad == 0)
