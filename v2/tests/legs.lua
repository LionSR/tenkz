-- A leg begins on the side of its tensor, wherever its wire goes, and the names of legs that end side by side
-- do not touch, nor do those of tensors;  flow  alone is  down-up .  The sizes of the texts are invented, so no
-- TeX is needed.
--   \tn{ T : gate, wide=2, down! & \\ & & A \\ \wire T.down, A.left }
loadfile 'tex/tenkz2.lua' 'tex/tenkz2.lua'
local N, Source, Picture = require_tenkz 'net', require_tenkz 'source', require_tenkz 'picture'
local world = require_tenkz 'declare'.world ''
local GLYPH, HIGH, EPS = .35, .7, 1e-3

-- the width of a text: control words and letters are one glyph each
local function width(text) return GLYPH * #text:gsub('\\%a+', 'x'):gsub('[{}^_%s]', '') end

local function drawn(text)
  local p = Picture.new(N.elaborate(Source.pictures_in(Source.formula(world, text))[1]))
  for i, t in ipairs(p.texts) do p:measured(i, width(t.text), HIGH, 0) end
  return p:code(), p.net
end

local bad, count = {}, 0
local function expect(good, text, what)
  count = count + 1
  if not good then bad[#bad + 1] = text .. ': ' .. what end
end

-- ---------------------------------------------------------------- names
for _, text in ipairs {
  '\\tn{ A : up=\\alpha\\beta\\gamma\\delta abcd & B : up=\\alpha\\beta\\gamma\\delta abcd & C : up=x }',
  '\\tn{ T : gate, wide=2, up={abcdefgh,abcdef} & }',
  '\\tn{ A : up*2={abcd,efgh} & A : up*2={abcd,efgh} }',
  '\\tn{ A : up*3={abc,,def} }',
  '\\tn{ A : right*4={a,b,c,d} }',
  '\\circuit[upward, down={abcdefgh,abcdefgh}]{ U & \\\\ & U }',
  '\\tn{ abcdefgh : dot, label=below & bcdefghi : dot, label=below & c : dot, label=below }',
  '\\graph{ abcdefgh : dot, label=above \\at (0,0) \\\\ bcdefghi : dot, label=above \\at (1,0) }',
} do
  local boxes = {}
  for x, y, name in drawn(text):gmatch '\\tntext%b[]{([-.%d]+)}{([-.%d]+)}(%b{})' do
    name = name:match '^{\\%a+style (.*)}$' or name:sub(2, -2)
    boxes[#boxes + 1] = { x = tonumber(x), y = tonumber(y), w = width(name), name = name }
  end
  expect(#boxes > 1, text, 'its names are not found')
  for i, a in ipairs(boxes) do for j = i + 1, #boxes do
    local b = boxes[j]
    expect(math.abs(a.x - b.x) > (a.w + b.w) / 2 or math.abs(a.y - b.y) > HIGH, text, a.name .. ' touches ' .. b.name)
  end end
end

-- ---------------------------------------------------------------- feet
for _, text in ipairs {
  '\\tn{ T : gate, wide=2, down! & \\\\ & & A \\\\ \\wire T.down, A.left }',
  '\\tn{ T : gate, wide=3, up! & & \\\\ & & & A \\\\ \\wire T.up, (4,3), A.up }',
  '\\tn{ T : tall=2, right! & & \\\\ & & \\\\ & & A \\\\ \\wire T.right, A.left }',
} do
  local _, net = drawn(text)
  for _, n in ipairs(net.nodes) do for _, l in ipairs(n.kind == 'tensor' and n.legs or {}) do
    local on_side = math.abs(l.p[1] - n.x) < n.w / 2 + EPS and math.abs(l.p[2] - n.y) < n.h / 2 + EPS
    expect(on_side, text, ('the leg %s begins beside %s'):format(l.word, n.text))
  end end
end

-- ---------------------------------------------------------------- the way through an operator
do
  local text = '\\tn{ A : mpo, %s \\\\ B : mps }'
  local alone, written = drawn(text:format 'flow'), drawn(text:format 'flow=down-up')
  expect(alone == written, text:format 'flow', 'is not the same as flow=down-up')
end

print(table.concat(bad, '\n') .. (#bad > 0 and '\n' or '') .. ('legs: %d checks, %d wrong'):format(count, #bad))
os.exit(#bad == 0)
