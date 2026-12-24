-- To draw a network does not change it: afterwards it is the same down to the last field, and drawn again
-- it gives the same code.  The sizes of the texts are invented, so no TeX is needed.
--   texlua tests/picture.lua 2 3     the second third of the pictures
local samples = dofile 'tests/samples.lua'
local N, Picture = require_tenkz 'net', require_tenkz 'picture'

-- everything that can be reached from a network, except what the document declares:  seen[table][key] = value
local function photograph(net)
  local seen, list = { [net.world] = {} }, { net }
  for _, t in ipairs(list) do if not seen[t] then
    seen[t] = {}
    for k, v in pairs(t) do
      seen[t][k] = v
      if type(k) == 'table' then list[#list + 1] = k end
      if type(v) == 'table' then list[#list + 1] = v end
    end
  end end
  return seen
end

-- the first field that is not as in the photograph
local function changed(seen)
  for t, fields in pairs(seen) do if next(fields) ~= nil then
    for k, v in pairs(t) do if fields[k] ~= v then return k end end
    for k in pairs(fields) do if t[k] == nil then return k end end
  end end
end

local function drawn(net)
  local p = Picture.new(net)
  for i, t in ipairs(p.texts) do p:measured(i, .3 + .4 * #t.text, .7, .2) end
  return p:code()
end

local function trial(w, picture)
  local net = N.elaborate(w, picture)
  local before = photograph(net)
  local first = drawn(net)
  local field = changed(before)
  if field then return 'drawing has changed the field ' .. tostring(field) end
  return first ~= drawn(net) and 'drawn again it is another picture' or nil
end

local count, bad = 0, {}
for title, w, pictures in samples(tonumber(arg[1]), tonumber(arg[2])) do
  for _, picture in ipairs(pictures) do
    count = count + 1
    local ok, why = pcall(trial, w, picture)
    if not ok or why then
      bad[#bad + 1] = ('%s: %s: %s'):format(title, ok and why or type(why) == 'table' and why.tenkz or why, picture.body)
    end
  end
end
for i = 1, math.min(#bad, 10) do print(bad[i]) end
print(('picture: %d networks, %d changed by drawing'):format(count, #bad))
os.exit(#bad == 0)
