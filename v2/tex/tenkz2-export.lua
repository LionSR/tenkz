-- tenkz2, export: the networks of a document as JSON, for programs that know nothing of
-- pictures.
--
--   network   .tensors   { label =, conjugate =, ports = }
--             .wires     { a, b }: two ends, written as in meaning
--             .loops     the number of circles of bare wire
--   chain     .line .pictures    the networks of a proof, from its first to its last picture
local S = require_tenkz 'syntax'
local Source = require_tenkz 'source'
local C = require_tenkz 'check'
local X = {}

-- ---------------------------------------------------------------- JSON
local function quote(s)
  return '"' .. s:gsub('[%c"\\]', function(c) return ('\\u%04x'):format(c:byte()) end) .. '"'
end

-- a table is a list if it has a first entry or none at all
function X.json(v)
  if type(v) == 'string' then return quote(v) elseif type(v) ~= 'table' then return tostring(v) end
  local out = {}
  if v[1] ~= nil or next(v) == nil then
    for i, x in ipairs(v) do out[i] = X.json(x) end
    return '[' .. table.concat(out, ',') .. ']'
  end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys)
  for i, k in ipairs(keys) do out[i] = quote(k) .. ':' .. X.json(v[k]) end
  return '{' .. table.concat(out, ',') .. '}'
end

-- ---------------------------------------------------------------- networks
local function network(G)
  local tensors = {}
  for v = 1, G.n do
    tensors[v] = { label = S.key(G.label[v]), conjugate = G.bar[v], ports = G.ports[v] }
  end
  return { tensors = tensors, wires = G:wires(), loops = G.loops }
end

-- every chain of a document, with some number of extra copies in place of the dots
function X.chains(T, src, copies)
  local w, out = T.fresh(src), {}
  for i, proof in ipairs(Source.proofs(w, src)) do
    local networks = {}
    local function add(formula)
      for _, picture in ipairs(Source.pictures_in(formula)) do
        networks[#networks + 1] = network(C.build(w, picture, copies))
      end
    end
    add(proof.steps[1].before)
    for _, step in ipairs(proof.steps) do add(step.after) end
    out[i] = { line = proof.line, pictures = networks }
  end
  return out
end

return X
