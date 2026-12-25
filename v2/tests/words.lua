-- One word, one meaning: a word is a type, a shape, an option, ... but not two of them, unless both
-- are about the same thing.  Those are listed here with what they are about.  Names of themes are no
-- words, they stand only behind  theme= .
-- One name, one look: what is declared for a name holds wherever it stands.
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
  green = { 'X', 'X_i', '\\bar X', '\\hat X_i', 'X^{-1}', 'X_i^{[k]}' }, gray = { 'X_L', '\\bar X_L', 'X_L^\\dagger', 'X_L^{-1}' },
  red = { 'X^<', 'X^<_{g,h}', 'X_g^<', '\\bar X^<', '\\tilde X', '\\tilde X_i', "X'", "X'_i", "X_i'" },
  blue = { 'X^\\dagger', 'X_k^\\dagger', 'X^\\dagger_{k,l}' },
}
local looks = 0
for colour, names in pairs(LOOKS) do for _, name in ipairs(names) do for _, place in ipairs(PLACES) do
  local text, found = place:gsub('%%s', function() return name end), 'nothing'
  for _, n in ipairs(N.elaborate(world, Source.pictures_in(Source.formula(world, text))[1]).nodes) do
    if n.text == name then found = n.look.tint end
  end
  looks = looks + 1
  if found ~= colour then bad[#bad + 1] = ('%s  is %s in  %s'):format(name, found, text) end
end end end
table.sort(bad)
for _, line in ipairs(bad) do print(line) end
print(('words: %d words and %d names in their places, %d with two meanings'):format(count, looks, #bad))
os.exit(#bad == 0)
