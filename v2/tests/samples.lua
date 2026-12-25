-- The samples, for the tests in Lua:
--
--   local samples = dofile 'tests/samples.lua'
--   for title, pictures in samples(2, 3) do ... end      every third one; all without numbers
--
--   title      FILE | heading
--   pictures   those of the sample, behind  names.tex  and the head of its file, see source
loadfile 'tex/tenkz2.lua' 'tex/tenkz2.lua'
local Source = require_tenkz 'source'

local function text(path)
  local f = assert(io.open(path))
  local s = f:read 'a'
  f:close()
  return s
end

local function samples(share, shares)
  local names, list, k = text 'samples/names.tex', {}, 0
  for file in lfs.dir 'samples' do if file:match '%.txt$' then
    local head, entries = ('\n' .. text('samples/' .. file)):match '^(.-)(\n## .*)$'
    for title, code in (entries:gsub('\n## ', '\n\0')):gmatch '%z([^\n]*)\n(%Z*)' do
      list[#list + 1] = { file:match '^%w+' .. ' | ' .. title, head, code }
    end
  end end
  table.sort(list, function(a, b) return a[1] < b[1] or a[1] == b[1] and a[3] < b[3] end)
  return function()
    repeat k = k + 1 until not list[k] or k % (shares or 1) == (share or 1) % (shares or 1)
    if not list[k] then return end
    local title, head, code = table.unpack(list[k])
    local front, own = names .. head .. '\n', {}
    for _, p in ipairs(Source.of(front .. code, 'samples/'):pictures()) do if p.at > #front then own[#own + 1] = p end end
    return title, own
  end
end

return samples
