-- tenkz2, notation: how states, measurements and noise look in the picture of a circuit.  What  program
-- writes in a picture is what  history  reads there, so both are here; for gates see  gateset .
local S = require_tenkz 'syntax'
local Notation = {}

local function key(text) return S.key(S.label(text)) end

-- ---------------------------------------------------------------- states
-- the first state of a basis is what a reset leaves
local FIRST = { X = '|+\\rangle', Y = '|{+i}\\rangle', Z = '|0\\rangle' }
-- the second one, and the gate that makes it from the first
local SECOND = { X = { '|-\\rangle', 'z' }, Y = { '|{-i}\\rangle', 'z' }, Z = { '|1\\rangle', 'x' } }
local STATE = {}
for basis, text in pairs(FIRST) do STATE[key(text)] = { basis = basis } end
for basis, x in pairs(SECOND) do STATE[key(x[1])] = { basis = basis, gate = x[2] } end

-- the state that a reset in a basis leaves
function Notation.ket(basis) return FIRST[basis] end

-- How a state is prepared:  { basis =, gate = } , a reset and what follows it if there is a gate; nothing if
-- it is not one that everybody knows.
function Notation.state(text) return STATE[key(text)] end

-- ---------------------------------------------------------------- measurements
-- the meter of a basis
function Notation.meter(basis) return basis == 'Z' and '\\meter' or 'M_' .. basis end
function Notation.basis(text) return text:match '^M_{?([XYZ])}?$' or 'Z' end

-- ---------------------------------------------------------------- noise
-- the letter in a picture, the name in Stim, on how many qubits it is, and how many probabilities it has
local NOISE = {
  { 'X', 'X_ERROR', 1, 1 }, { 'Y', 'Y_ERROR', 1, 1 }, { 'Z', 'Z_ERROR', 1, 1 },
  { 'D', 'DEPOLARIZE1', 1, 1 }, { 'D', 'DEPOLARIZE2', 2, 1 },
  { 'P', 'PAULI_CHANNEL_1', 1, 3 }, { 'P', 'PAULI_CHANNEL_2', 2, 15 },
  { 'H', 'HERALDED_ERASE', 1, 1 }, { 'I', 'I_ERROR', 1 },
}
-- Each noise by its name:  { qubits =, args =, heralded = } .  One that is heralded writes a bit, as a
-- measurement does, which says that it happened.
Notation.noise = {}
local letter_of, noise_of = {}, {}
for _, x in ipairs(NOISE) do
  local letter, name, qubits, args = table.unpack(x)
  Notation.noise[name] = { qubits = qubits, args = args, heralded = letter == 'H' }
  letter_of[name], noise_of[letter .. qubits] = letter, name
end

-- does it write a bit?
function Notation.is_heralded(name) return Notation.noise[name] ~= nil and Notation.noise[name].heralded end

-- The cell of a noise on its k-th qubit.  A product of Pauli operators,  E XZ , has cells  E_X  and  E_Z .
function Notation.fault(name, k)
  local product = name:match '^E (%u+)$'
  return '\\mathcal ' .. (product and 'E_' .. product:sub(k, k) or letter_of[name])
end
-- the name of the noise in some cells; nothing if it has none
function Notation.noise_in(cells)
  local product = ''
  for _, c in ipairs(cells) do product = product .. (c.text:match '^\\mathcal%s*{?E}?_{?([XYZ])}?$' or '') end
  if #product == #cells then return 'E ' .. product end
  return noise_of[(cells[1].text:match '^\\mathcal%s*{?(%u)}?$' or '') .. #cells]
end

-- its probabilities as the value of  noise=.1/.2
function Notation.rates(args)
  for _, a in ipairs(args) do if a:find '/' then S.fail('a probability is a number, not  %s', a) end end
  return table.concat(args, '/')
end
-- and back
function Notation.args(rates) return rates and S.split(rates, '/') or {} end

return Notation
