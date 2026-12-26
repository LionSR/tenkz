-- One word, one meaning: a word is a type, a shape, an option, ... but not two of them, unless both
-- are about the same thing.  Those are listed here with what they are about.  Names of themes are no
-- words, they stand only behind  theme= .
-- One name, one look: what is declared for a name holds wherever it stands, for its transpose with the legs
-- exchanged; and a text that is no tensor has nothing of the tensor with this name.
loadfile 'tex/tenkz2.lua' 'tex/tenkz2.lua'
local W, Space = require_tenkz 'world', require_tenkz 'space'
local Read, Line = require_tenkz 'read', require_tenkz 'line'
local SAME = {
  dot = 'a dot, and how large one is', badge = 'a small number', note = 'a text at a thing',
  label = 'the text of a thing', text = 'a text', face = 'a polygon', bead = 'a small dot on a wire',
  paint = 'another colour for what is there', over = 'which line is above', under = 'which line is below', mid = 'the middle',
  change = 'what a step replaces', ['end'] = 'the end of a wire', joint = 'a point where lines meet',
  remark = 'what is said about a thing', shape = 'the shape of a tensor, of all tensors',
  size = 'the size of a tensor, of all tensors', wire = 'a wire',
  peps = 'a tensor of a plane with a physical leg, and such a plane',
  coarse = 'a block of sites', rowgap = 'the distance of two rows', legs = 'the legs of a tensor, of all tensors', trace = 'the last is joined to the first',
}
local w = require_tenkz 'declare'.world ''
local kinds = {
  type = w.types, shape = w.shapes, layout = w.layouts, colour = w.colours,
  direction = { Space.DIR, Space.DIAGONAL }, part = W.PART, option = { W.LOOK, W.NUMBER, W.SHORT, W.TONE },
  ['option of a wire'] = Line.WORDS, ['option of a picture'] = require_tenkz 'options'.PICTURE, clause = Read.CLAUSE,
  ['number of a theme'] = require_tenkz 'theme'.NUMBER,
}
local of = {}
for kind, words in pairs(kinds) do
  for _, list in ipairs(#words > 0 and words or { words }) do for word in pairs(list) do
    word = tostring(word):gsub('^\\', '')
    of[word] = of[word] or {}
    of[word][#of[word] + 1] = kind
  end end
end
local bad, count = {}, 0
for word, list in pairs(of) do
  count = count + 1
  table.sort(list)
  if #list > 1 and not SAME[word] then bad[#bad + 1] = word .. ': ' .. table.concat(list, ', ') end
end

local N, Source = require_tenkz 'net', require_tenkz 'source'
local world = require_tenkz 'declare'.world [[
  \tndeclare{X}{matrix, green} \tndeclare{X^<, \tilde X, X'}{matrix, red}
  \tndeclare{X^\dagger}{matrix, blue} \tndeclare{X_L}{matrix, gray} ]]
local PLACES = { '\\tn{ %s }', '\\tn{ A & %s) \\\\ B & }', '\\tn{ (%s & A \\\\ & B }', '\\tn{ A \\\\ %s \\at (2,1) }',
  '\\tn{ A & %s) & (B \\\\ A & & }', '\\tn{ %s & | \\\\ \\wire (1,2), (2,3) }', '\\tn[lattice]{ %s \\on (1,1)..(2,1) }',
  '\\tn{ \\coarse{2} %s }' }
local LOOKS = {
  green = { 'X', 'X_i', '\\bar X', '\\hat X_i', 'X^{-1}', 'X_i^{[k]}', '(X_i)', '(X)^{\\mathsf T}' }, gray = { 'X_L', '\\bar X_L', 'X_L^\\dagger', 'X_L^{-1}' },
  red = { 'X^<', 'X^<_{g,h}', 'X_g^<', '\\bar X^<', '\\tilde X', '\\tilde X_i', "X'", "X'_i", "X_i'" },
  blue = { 'X^\\dagger', 'X_k^\\dagger', 'X^\\dagger_{k,l}', '(X^\\dagger)^{-1}' },
}
local looks = 0
for colour, names in pairs(LOOKS) do for _, name in ipairs(names) do for _, place in ipairs(PLACES) do
  local text, found = place:gsub('%%s', function() return name end), 'nothing'
  for _, n in ipairs(N.elaborate(Source.pictures_in(Source.formula(world, text))[1]).nodes) do
    if n.text == name then found = n.look.tint end
  end
  looks = looks + 1
  if found ~= colour then bad[#bad + 1] = ('%s  is %s in  %s'):format(name, found, text) end
end end end
-- What is said about a leg by the type, for the name and in the cell: the later wins, for one leg as for all.
local LEGS = {
  { 'up![red]', '', '', 'red' }, { 'up![red]', 'up[blue]', '', 'red,blue' }, { 'up![red]', '', 'up[green]', 'red,green' },
  { 'up[red]', '', 'up_1[green]', 'red,green', 'red' }, { 'up![red]', 'up[blue]', 'up[green]', 'red,blue,green' },
  { 'up*2', '', 'up_2[green]', '', 'green' }, { 'up', 'up_1[blue]', '', 'blue', '' },
  { 'up*2, up_2[red]', '', '', '', 'red' }, { 'up*2, up_1[red]', 'up_2[blue]', '', 'red', 'blue' },
  { 'up*2[red]', 'up_2[blue]', 'up_2[green]', 'red', 'red,blue,green' }, { 'up_2', 'up_2[blue]', '', 'blue' },
  { 'up', 'up![blue]', '', 'blue' }, { 'up', '', 'up!', '' }, { 'up', 'up[red]', 'up!', 'red' },
  { 'up_{1,2}[red]', 'up[blue]', 'up_1[green]', 'red,blue,green', 'red,blue' }, { 'up', '', 'up*2[green]', 'green', 'green' },
}
local Picture = require_tenkz 'picture'
for _, case in ipairs(LEGS) do
  local text = ('\\tntype{t}{%s}\\tndeclare{X}{t, %s} \\tn{ X : wide=2, %s }'):format(table.unpack(case))
  local picture = Picture.new(N.elaborate(Source.of(text, ''):pictures()[1]))
  for i in ipairs(picture.texts) do picture:measured(i, 1, .7, .2) end
  local found = {}
  for style in picture:code():gmatch '\\tnwire%[(.-)%]' do found[#found + 1] = style:gsub('^tnhue,', '') end
  looks = looks + 1
  if table.concat(found, ' ') ~= table.concat(case, ' ', 4) then
    bad[#bad + 1] = ('legs  %s  in  %s'):format(table.concat(found, ' '), text)
  end
end
local function drawn(text)
  local picture = Picture.new(N.elaborate(Source.of(text, ''):pictures()[1]))
  for i in ipairs(picture.texts) do picture:measured(i, 1, .7, .2) end
  return picture:code()
end
-- declarations, a picture, and what it is without them
local SPELLED = {
  { '\\tndeclare{W}{isometry}', 'W^\\dagger & \\\\ W_k & ', 'W^\\dagger : coisometry & \\\\ W_k : isometry & ' },
  { '\\tndeclare{W}{coisometry}', 'W & \\\\ W^T_k & ', 'W : coisometry & \\\\ W^T_k : isometry & ' },
  { '\\tndeclare{VW}{isometry}', '(VW)^\\dagger & \\\\ ((VW)^T)^\\dagger & ',
    '(VW)^\\dagger : coisometry & \\\\ ((VW)^T)^\\dagger : isometry & ' },
  { '\\tndeclare{F}{fuse}', 'F & F^\\dagger \\\\ & ', 'F : fuse & F^\\dagger : split \\\\ & ' },
  { '\\tndeclare{F}{vertex}', 'F & \\\\ F^\\dagger & ', 'F : vertex & \\\\ F^\\dagger : covertex & ' },
  { '\\tndeclare{v}{gate, down=none}', '\\bar v^\\dagger \\\\ v ', '\\bar v^\\dagger : gate, up=none \\\\ v : gate, down=none ' },
  { '\\tndeclare{v}{left=none}', 'v & v^\\dagger ', 'v : left=none & v^\\dagger : right=none ' },
  { '\\tndeclare{C}{gate, wide=3, up*2}', 'C^\\top & & ', 'C^\\top : gate, wide=3, down*2 & & ' },
  { '\\tndeclare{V}{isometry}\\tndeclare{V^\\dagger}{gate}', 'V^\\dagger ', 'V^\\dagger : gate ' },
  -- a tensor with legs along and across has no transpose
  { '\\tndeclare{a}{mps, left=none}', 'a^\\dagger & a ', 'a^\\dagger : mps, left=none & a : mps, left=none ' },
}
local TEXTS = { 'x \\\\ a : note, below \\on (1,1)', 'x \\\\ a : region, right \\on (1,1)', '[ x & x ]_a', '{ x & x }^a',
  'x & x \\\\ x & x \\\\ a \\face (1,1), (2,1), (2,2)', 'x \\\\ a : badge \\on (1,1)', 'a : text & x' }
for _, text in ipairs(TEXTS) do
  SPELLED[#SPELLED + 1] = { '\\tndeclare{a}{mps, gray, left=none, size=2}', text, text }
end
for _, case in ipairs(SPELLED) do
  local found, wanted = drawn(case[1] .. '\\tn{ ' .. case[2] .. '}'), drawn('\\tn{ ' .. case[3] .. '}')
  looks = looks + 1
  if found ~= wanted then bad[#bad + 1] = ('%s \\tn{ %s}  is not  \\tn{ %s}'):format(case[1], case[2], case[3]) end
end
table.sort(bad)
for _, line in ipairs(bad) do print(line) end
print(('words: %d words and %d names in their places, %d with two meanings'):format(count, looks, #bad))
os.exit(#bad == 0)
