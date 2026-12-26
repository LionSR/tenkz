-- Whatever stands behind a word of the language, a picture is drawn or the mistake is told in words of the
-- language: every word at every kind of place, without a value, with an empty one and with some others.
loadfile 'tex/tenkz2.lua' 'tex/tenkz2.lua'
local W, Space, Line = require_tenkz 'world', require_tenkz 'space', require_tenkz 'line'
local N, Source, Picture = require_tenkz 'net', require_tenkz 'source', require_tenkz 'picture'
local world = require_tenkz 'declare'.world ''
local WORDS = {
  cell = { world.types, world.shapes, world.colours, Space.DIR, Space.DIAGONAL, W.PART, W.LOOK, W.NUMBER, W.SHORT, W.TONE },
  wire = { Line.WORDS }, picture = { require_tenkz 'options'.PICTURE, world.layouts },
}
local PLACES = {
  cell = { '\\tn{ A : %s & B }', '\\tn{ : %s & B }', '\\tn{ A : mpo, %s \\\\ B : mps }', '\\tn{ : gate, %s }',
    '\\tn[lattice]{ A : %s \\at (1,1) }', '\\circuit{ H : %s & X }', '\\tn{ A & B \\\\ "x" : note, %s \\on (1,1) }' },
  wire = { '\\tn{ A & B \\\\ \\wire A, B : %s }' }, picture = { '\\tn[%s]{ A & B }' },
}
local VALUES = { '', '=', '=x', '=2', '=left', '={}' }

local function draw(text)
  local picture = Picture.new(N.elaborate(Source.pictures_in(Source.formula(world, text))[1]))
  for i in ipairs(picture.texts) do picture:measured(i, .8, .7, 0) end
  picture:code()
end
-- a mistake of the user is a table with its message, everything else is one of ours
local function told(e) return type(e) == 'table' and e.tenkz and true or tostring(e) end

local count, bad = 0, {}
for kind, lists in pairs(WORDS) do
  local seen = {}
  for _, list in ipairs(lists) do for word in pairs(list) do
    if not seen[word] then
      seen[word] = true
      for _, place in ipairs(PLACES[kind]) do for _, value in ipairs(VALUES) do
        local text = place:gsub('%%s', function() return word .. value end)
        local ok, e = xpcall(draw, told, text)
        count = count + 1
        if not ok and e ~= true then bad[#bad + 1] = text .. '   ' .. e end
      end end
    end
  end end
end
table.sort(bad)
for _, line in ipairs(bad) do print(line) end
print(('told: %d words with and without a value, %d end in an error of the compiler'):format(count, #bad))
os.exit(#bad == 0 and 0 or 1)
