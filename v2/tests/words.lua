-- One word, one meaning: a word is a type, a shape, an option, ... but not two of them, unless both
-- are about the same thing.  Those are listed here with what they are about.  Names of themes are no
-- words, they stand only behind  theme= .
kpse.set_program_name 'lualatex'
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
table.sort(bad)
for _, line in ipairs(bad) do print(line) end
print(('words: %d words, %d with two meanings'):format(count, #bad))
os.exit(#bad == 0)
