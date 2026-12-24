-- A theme changes how a picture looks and never what it is: a network is made once and drawn in every style
-- sheet, for every picture of the samples.  Every sheet may be used without the modules it speaks of.
--   texlua tests/themes.lua 2 3         the second third of the pictures, each in every third sheet
--   texlua tests/themes.lua 2 3 all     in all of them
local samples = dofile 'tests/samples.lua'
local N, Picture, Declare = require_tenkz 'net', require_tenkz 'picture', require_tenkz 'declare'

local themes = { 'soft' }
for name in pairs(require_tenkz 'files'.themes()) do themes[#themes + 1] = name end
table.sort(themes)
local bad = {}
for _, name in ipairs(themes) do
  local ok, e = pcall(Declare.world, '\\usepackage[tree]{tenkz2}\\tnset{theme=' .. name .. '}')
  if not ok then bad[#bad + 1] = name .. ' alone: ' .. tostring(e) end
end

-- the code of a network in a theme; the sizes of the texts are invented
local function drawn(net, theme)
  net.world.theme = theme
  local p = Picture.new(net)
  for i, t in ipairs(p.texts) do p:measured(i, .3 + .4 * #t.text, .7, .2) end
  return p:code()
end

local count, step = 0, arg[3] == 'all' and 1 or 3
for title, w, pictures in samples(tonumber(arg[1]), tonumber(arg[2])) do
  for _, picture in ipairs(pictures) do if not picture.opt:find 'theme' then
    local net = N.elaborate(w, picture)
    count = count + 1
    for i = 1 + count % step, #themes, step do
      local ok, e = pcall(drawn, net, themes[i])
      if not ok then
        local why = type(e) == 'table' and e.tenkz or e
        bad[#bad + 1] = ('%s, %s: %s: %s'):format(title, themes[i], why, picture.body)
      end
    end
  end end
end
for i = 1, math.min(#bad, 10) do print(bad[i]) end
print(('themes: %d pictures, each in %d of %d themes, %d errors'):format(count, #themes // step, #themes, #bad))
os.exit(#bad == 0)
