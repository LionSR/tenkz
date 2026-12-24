-- What the samples mean does not change behind one's back.  networks.txt has a line for every sample: how
-- many things, wires between them and open ends its pictures have, and a sum over all their connections.
-- Nor do large networks become slow.
--   texlua tests/networks.lua            compare
--   texlua tests/networks.lua --write    accept what the samples mean now; the difference is for review
kpse.set_program_name 'lualatex'
local T = dofile 'tex/tenkz2.lua'
local N, Source, md5 = require_tenkz 'net', require_tenkz 'source', require 'md5'
local Space = require_tenkz 'space'
local FILE = 'tests/networks.txt'
local function text(path)
  local f = assert(io.open(path))
  local s = f:read 'a'
  f:close()
  return s
end

-- the tensors in the order of their places, and of each the legs with what they are joined to
local function connections(net)
  local nodes, number, out, joined = {}, {}, {}, 0
  for i, n in ipairs(net.nodes) do
    local p = n.lo and Space.middle(n) or { 0, 0, 0 }
    nodes[i] = { p[1], p[2], p[3], i, node = n }
  end
  table.sort(nodes, Space.precedes)
  for i, v in ipairs(nodes) do number[v.node] = i end
  for i, v in ipairs(nodes) do
    local legs = {}
    for k, l in ipairs(v.node.legs) do
      local other = l.to and number[l.to.node]
      joined = joined + (other and 1 or 0)
      legs[k] = (l.word or '') .. (other and '>' .. other or '')
    end
    table.sort(legs)
    out[i] = v.node.kind .. ' ' .. v.node.text .. ' ' .. table.concat(legs, ' ')
  end
  return table.concat(out, '\n'), #nodes, joined // 2, #net.open
end

-- the pictures of a sample in one line
local function meaning(w, code)
  local sum, all = { 0, 0, 0 }, {}
  for i, picture in ipairs(Source.pictures_in(Source.formula(w, code))) do
    local found = { connections(N.elaborate(w, picture)) }
    all[i] = found[1]
    for k = 1, 3 do sum[k] = sum[k] + found[k + 1] end
  end
  return ('%d things, %d wires, %d ends, %s'):format(sum[1], sum[2], sum[3],
    md5.sumhexa(table.concat(all, '\n')):sub(1, 8))
end

local names, now = text 'samples/names.tex', {}
for file in lfs.dir 'samples' do if file:match '%.txt$' then
  local head, entries = ('\n' .. text('samples/' .. file)):match '^(.-)(\n## .*)$'
  for title, code in (entries:gsub('\n## ', '\n\0')):gmatch '%z([^\n]*)\n(%Z*)' do
    local ok, line = pcall(meaning, T.fresh(names .. head .. '\n' .. code), code)
    now[#now + 1] = ('%s | %s: %s'):format(file:match '^%w+', title, ok and line or 'no network, ' .. (line.tenkz or line):gsub('%s+', ' '))
  end
end end
table.sort(now)
if arg[1] == '--write' then
  local f = assert(io.open(FILE, 'w'))
  f:write(table.concat(now, '\n'), '\n')
  f:close()
end

local expected, bad = {}, {}
for title, line in text(FILE):gmatch '([^\n]*): ([^:\n]*)' do expected[title] = line end
for _, l in ipairs(now) do
  local title, line = l:match '^(.*): ([^:]*)$'
  if expected[title] ~= line then
    bad[#bad + 1] = ('%s\n   is   %s\n   was  %s'):format(title, line, expected[title] or 'not there')
  end
end
for i = 1, math.min(#bad, 20) do print(bad[i]) end
print(('networks: %d samples, %d mean something else than in %s'):format(#now, #bad, FILE))

-- four times as many tensors may take ten times as long and not a hundred times
local function seconds(size)
  collectgarbage()
  local start = os.clock()
  N.elaborate(T.fresh '', { command = '\\tn', opt = 'peps', body = ('T \\for x=1..%d, y=1..%d'):format(size, size) })
  return os.clock() - start
end
local growth = seconds(16) / seconds(8)
if growth > 20 then print(('networks: 256 tensors take %.0f times as long as 64'):format(growth)) end
os.exit(#bad == 0 and growth <= 20)
