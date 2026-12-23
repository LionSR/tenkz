-- tenkz2, export of networks as JSON.
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local C = require_tenkz 'check'
local X = {}

-- ---------------------------------------------------------------- JSON
local function quote(s) return '"' .. s:gsub('[%c"\\]', function(c) return ('\\u%04x'):format(c:byte()) end) .. '"' end
local function json(v)
  if type(v) == 'table' then
    local out = {}
    if v[1] ~= nil or next(v) == nil then for i, x in ipairs(v) do out[i] = json(x) end; return '[' .. table.concat(out, ',') .. ']' end
    local keys = {}; for k in pairs(v) do keys[#keys + 1] = k end; table.sort(keys)
    for i, k in ipairs(keys) do out[i] = quote(k) .. ':' .. json(v[k]) end
    return '{' .. table.concat(out, ',') .. '}'
  elseif type(v) == 'string' then return quote(v) end
  return tostring(v)
end
X.json = json

-- tensors with ports; every wire joins two ends, an outer end is written  side.number
function X.network(net)
  local G = C.graph(net)
  local t, wires = {}, {}
  for v = 1, G.n do
    local base, conj = S.star(G.label[v])
    t[v] = { label = S.key(base), conjugate = conj, ports = G.ports[v] }
  end
  for a, b in pairs(G.mate) do if a < b then wires[#wires + 1] = { a, b } end end
  table.sort(wires, function(p, q) return p[1] < q[1] end)
  return { tensors = t, wires = wires, loops = G.loops }
end

-- every picture of every chain
function X.chains(T, src, copies)
  local w = T.fresh(src)
  local out = {}
  for _, p in ipairs(C.proofs(src)) do
    local list = {}
    local function add(side) for _, x in ipairs(side) do if type(x) == 'table' then list[#list + 1] = X.network(N.elaborate(w, x.opt, x.body, copies)) end end end
    add(p.steps[1].before)
    for _, s in ipairs(p.steps) do add(s.after) end
    out[#out + 1] = { line = p.line, pictures = list }
  end
  return out
end

return X
