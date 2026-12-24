-- A theme changes how a picture looks and never what it is: every picture of the samples has the same
-- network in every style sheet, and every sheet may be used without the modules it speaks of.
--   texlua tests/themes.lua 2 3     the second third of the pictures
kpse.set_program_name 'lualatex'
local T = dofile 'tex/tenkz2.lua'
local N, Source = require_tenkz 'net', require_tenkz 'source'
local function text(path)
  local f = assert(io.open(path))
  local s = f:read 'a'
  f:close()
  return s
end

local themes = { 'soft' }
for name in pairs(T.fresh ''.sheets()) do themes[#themes + 1] = name end
table.sort(themes)
local bad = {}
for _, name in ipairs(themes) do
  local ok, e = pcall(T.fresh, '\\usepackage[tree]{tenkz2}\\tnset{theme=' .. name .. '}')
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

local share, shares = tonumber(arg[1] or 1), tonumber(arg[2] or 1)
local count, place, names = 0, 0, text 'samples/names.tex'
for file in lfs.dir 'samples' do if file:match '%.txt$' then
  local s = text('samples/' .. file)
  local w = T.fresh(names .. (s:match '^(.-)\n## ' or '') .. '\n')
  for _, picture in ipairs(Source.pictures_in(Source.formula(w, s:gsub('\n## [^\n]*', '\n')))) do
    place = place + 1
    local mine = place % shares == share % shares and not picture.opt:find 'theme'
    if picture.body:find '#%d' then mine = false end                 -- the pattern of a macro
    count = count + (mine and 1 or 0)
    local first
    for _, name in ipairs(mine and themes or {}) do
      w.theme = name
      local ok, e = pcall(network, w, picture)
      first = first or e
      if not ok or e ~= first then bad[#bad + 1] = ('%s, %s: %s'):format(file, name, picture.body) end
    end
  end
end end
for i = 1, math.min(#bad, 10) do print(bad[i]) end
print(('themes: %d pictures in %d themes, %d differ'):format(count, #themes, #bad))
os.exit(#bad == 0)
