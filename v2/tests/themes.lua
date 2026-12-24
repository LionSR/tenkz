-- A theme changes how a picture looks and never what it is: every picture of the samples has the same
-- network in every style sheet, and every sheet may be used without the modules it speaks of.
--   texlua tests/themes.lua 2 3     the second third of the pictures
local samples = dofile 'tests/samples.lua'
local N, Declare = require_tenkz 'net', require_tenkz 'declare'

local themes = { 'soft' }
for name in pairs(require_tenkz 'files'.themes()) do themes[#themes + 1] = name end
table.sort(themes)
local bad = {}
for _, name in ipairs(themes) do
  local ok, e = pcall(Declare.world, '\\usepackage[tree]{tenkz2}\\tnset{theme=' .. name .. '}')
  if not ok then bad[#bad + 1] = name .. ' alone: ' .. tostring(e) end
end

-- the network of a picture as one text
local function network(w, picture)
  local net = N.elaborate(w, picture)
  local out = {}
  for _, n in ipairs(net.nodes) do
    local legs = {}
    for _, l in ipairs(n.legs) do
      legs[#legs + 1] = (l.word or '?') .. (l.to and l.to.node and '>' .. (l.to.node.text or '') or '')
    end
    out[#out + 1] = n.kind .. ' ' .. n.text .. ' ' .. table.concat(legs, ' ')
  end
  return table.concat(out, '\n')
end

local count = 0
for title, w, pictures in samples(tonumber(arg[1]), tonumber(arg[2])) do
  for _, picture in ipairs(pictures) do if not picture.opt:find 'theme' then
    local first
    count = count + 1
    for _, name in ipairs(themes) do
      w.theme = name
      local ok, e = pcall(network, w, picture)
      first = first or e
      if not ok or e ~= first then bad[#bad + 1] = ('%s, %s: %s'):format(title, name, picture.body) end
    end
  end end
end
for i = 1, math.min(#bad, 10) do print(bad[i]) end
print(('themes: %d pictures in %d themes, %d differ'):format(count, #themes, #bad))
os.exit(#bad == 0)
