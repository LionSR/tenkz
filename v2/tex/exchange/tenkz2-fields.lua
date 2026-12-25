-- tenkz2, fields: what a file with networks may say, see  format .  What nobody knows would be lost, so it is
-- refused.  A kind is a function that says what is wrong with a value, and nothing if it is right.
local S = require_tenkz 'syntax'
local Fields = {}

local function plain(name)
  return function(x) if type(x) ~= name then return ' is no ' .. name end end
end
local text, number, truth = plain 'string', plain 'number', plain 'boolean'

-- a list of things of one kind,  least  to  most  of them if this is said
local function list(kind, least, most)
  return function(x)
    if type(x) ~= 'table' or next(x) and x[1] == nil then return ' is no list' end
    if least and (#x < least or #x > most) then return (' has %d entries'):format(#x) end
    for k, one in ipairs(x) do
      local why = kind(one)
      if why then return ('[%d]%s'):format(k, why) end
    end
  end
end

-- things that have a name: each has the kind that  kind_of(name)  says
local function record(kind_of)
  return function(x)
    if type(x) ~= 'table' or x[1] ~= nil then return ' is no object' end
    for _, name in ipairs(S.sorted(x)) do
      local kind = kind_of(name)
      local why = not kind and ' is nothing that is known' or kind(x[name])
      if why then return ('.%s%s'):format(name, why) end
    end
  end
end
local function fields(kinds) return record(function(name) return kinds[name] end) end
local function all(kind) return record(function() return kind end) end

local tensor = fields {
  label = text, ports = list(text), conjugate = truth, at = list(number, 2, 3),
  gate = text, args = list(text), controls = number, open = number, when = list(text),
  pauli = text, minus = truth, bit = text, kind = text,
}
local parity = fields { name = text, of = list(text), at = list(text) }
local network
network = fields {
  tensors = list(tensor), wires = list(list(text, 2, 2)), loops = number, names = all(text),
  line = number, why = text,
  qubits = list(text), parities = list(parity), places = all(list(text)),
  gates = list(function(x) return network(x) end), name = text, args = list(text),
}
local document = fields {
  format = text, version = number, networks = list(network), proofs = list(list(number)),
}

-- fails if a document has anything that is not known, or that is of another kind
function Fields.check(x)
  local why = document(x)
  if why then S.fail('networks: %s', S.trim((why:gsub('^%.', '')))) end
end

return Fields
