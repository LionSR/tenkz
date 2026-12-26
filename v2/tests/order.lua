-- What lies above what: of two lines on the same way one sees the later one, of two regions that overlap both
-- borders, and a heading stands clear of every ground.  And one picture written in two ways is one picture.
loadfile 'tex/tenkz2.lua' 'tex/tenkz2.lua'
local N, Source, Picture = require_tenkz 'net', require_tenkz 'source', require_tenkz 'picture'
local bad, count = {}, 0

local function drawn(text)
  local picture = Picture.new(N.elaborate(Source.of(text, ''):pictures()[1]))
  for i in ipairs(picture.texts) do picture:measured(i, 1, .7, .2) end
  return picture:code()
end

-- in the code of the picture these patterns follow each other
local function expect(text, ...)
  local code, at = drawn(text), 1
  count = count + 1
  for _, pattern in ipairs { ... } do
    local _, last = code:find(pattern, at)
    if not last then
      bad[#bad + 1] = ('%s\n     there is no  %s  behind the others'):format(text, pattern)
      return
    end
    at = last + 1
  end
end
local RED, BLACK = '\\tnwire%[tnhue,red%]', '\\tnwire%[%]'
expect('\\graph{ \\wire (0,0)..(3,2) \\\\ \\wire (0,0), (3,0) : red }', BLACK, RED)
expect('\\graph{ \\wire (0,0), (3,0) : red \\\\ \\wire (0,0)..(3,2) }', RED, BLACK)
expect('\\tn{ A & B \\\\ \\wire (.5,0), (2.5,0) : red \\\\ \\wire (2.5,0), (.5,0) }', RED, BLACK)
expect('\\tn{ A & B & C \\\\ : region, red \\on (1,1)..(2,1) \\\\ : region, blue \\on (2,1)..(3,1) }',
  'tnregion%[fill=red', 'tnregion%[fill=blue', 'tnregion%[[^]]*draw=red[^]]*fill=none', 'tnregion%[[^]]*draw=blue[^]]*fill=none')

-- the caption is below the surface, and there are no numbers without a value
local HEIGHTS = { '\\graph[caption=t]{ : face \\face (0,0)..(3,2) }', '\\tn[caption=t]{ A \\\\ : region, pad=2 \\on A }' }
for _, text in ipairs(HEIGHTS) do
  local code, least = drawn(text), math.huge
  count = count + 1
  for path in code:gmatch '\\tn[fr]%a+%b[]%b{}' do
    for y in path:gmatch ',(%-?[%d.]+)%)' do least = math.min(least, tonumber(y)) end
  end
  local height = tonumber(code:match '\\tntext%b[]{[^{}]*}{([^{}]*)}')
  if code:find '%f[%a]nan' or code:find '%f[%a]inf' or not height or height > least then
    bad[#bad + 1] = text .. '\n     the caption stands on the ground'
  end
end

local TWICE = {
  { '\\graph{ \\wire (0,0)..(3,0) }', '\\graph{ \\wire (0,0), (3,0) }' },
  { '\\graph{ : dot \\at (a,b+1) \\for (a,b)={(0,0),(1,2)} }', '\\graph{ : dot \\at (0,1), (1,3) }' },
  { '\\graph{ : dot \\for (x,y)={(1,1),(1,2)} }', '\\graph{ : dot \\at (1,1), (1,2) }' },
  { '\\graph[let={u(k)=(k,1)}]{ \\wire (0,0), u(2) \\\\ u : text \\at (1,1) }',
    '\\graph{ \\wire (0,0), (2,1) \\\\ u : text \\at (1,1) }' },
}
for _, pair in ipairs(TWICE) do
  count = count + 1
  if drawn(pair[1]) ~= drawn(pair[2]) then bad[#bad + 1] = pair[1] .. '\n     is not  ' .. pair[2] end
end
print(table.concat(bad, '\n'))
print(('order: %d pictures, %d wrong'):format(count, #bad))
os.exit(#bad == 0)
