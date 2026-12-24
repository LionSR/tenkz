-- tenkz2, exchange: one form for all that is read and all that is written, see format.
--
--    OpenQASM  Stim  JSON  pictures  ->  networks  ->  pictures  TikZ  SVG  JSON  OpenQASM  Stim  quimb  Lean
--
-- What is new here is a file with  read(text)  or  write(program) , and a line below.
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local Source = require_tenkz 'source'
local Graph = require_tenkz 'meaning'
local History = require_tenkz 'history'
local Format = require_tenkz 'format'
local Exchange = {}

-- ---------------------------------------------------------------- pictures
-- What is no data, and not written into a file, stands apart:
--
--   document .from   of a TeX file:  .source  see there, and  .copies , how many stand for its dots
--   network .from    .picture  as it is written;  .why  a circuit is not read as one

-- The network of a picture; a circuit is read as one if it is one.
local function network(w, picture, copies)
  local net, why = N.elaborate(w, picture, copies), nil
  if net.scope == 'circuit' then
    local ok, program = pcall(History.of, net)
    if ok then return Format.of_program(program) end
    why = S.reason(program)
  end
  local out = Format.of_graph(Graph.of(net), net.V)
  out.from = { why = why }
  return out
end

-- The pictures of a source, and the chains of its proofs.  In place of dots there are some  copies  more
-- of what stands beside them.  Returns the document, and the pictures that are no network.
local function open_tex(path, copies)
  local source, networks, chains, skipped = Source.open(path), {}, {}, {}
  local function add(picture, line)
    local ok, result = pcall(network, source.world, picture, copies)
    if ok then
      result.from = result.from or {}
      result.line, result.from.picture, networks[#networks + 1] = line, picture, result
      return #networks
    end
    skipped[#skipped + 1] = { line = line, why = S.reason(result) }
  end
  local proofs = source:proofs()
  for _, picture in ipairs(source:pictures()) do
    local inside = false
    for _, p in ipairs(proofs) do inside = inside or p.first <= picture.at and picture.at <= p.last end
    if not inside then add(picture, picture.line) end
  end
  for i, proof in ipairs(proofs) do
    chains[i] = {}
    local function add_all(formula)
      for _, picture in ipairs(Source.pictures_in(formula)) do
        chains[i][#chains[i] + 1] = add(picture, proof.line)       -- nothing for one that is left out
      end
    end
    add_all(proof.steps[1].before)
    for _, step in ipairs(proof.steps) do add_all(step.after) end
  end
  local document = Format.document(networks, #chains > 0 and chains or nil)
  document.from = { source = source, copies = copies }
  return document, skipped
end

-- ---------------------------------------------------------------- reading
-- what  read  makes of the text in a file
local function from_text(read)
  return function(path)
    local f = io.open(path) or io.open(kpse.find_file(path, 'tex') or path)
    if not f then S.fail('there is no file %s', path) end
    local text = f:read 'a'
    f:close()
    return read(text)
  end
end
local function circuits(name)
  return from_text(function(text)
    return Format.document { Format.of_program(require_tenkz(name).read(text)) }
  end)
end
local OPEN = { tex = open_tex, json = from_text(Format.read), qasm = circuits 'qasm', stim = circuits 'stim' }

-- The networks in a file as a document, see format; the end of its name says its kind, and without one it
-- is a TeX file.  In place of the dots in its pictures there are so many copies.  Its pictures that are no
-- network are the second result:  { line =, why = } .
function Exchange.open(path, copies)
  local kind = path:match '%.(%w+)$' or 'tex'
  local open = OPEN[kind] or S.fail('.%s  is none of  %s', kind, table.concat(S.sorted(OPEN), '  '))
  local document, skipped = open(path, copies or 0)
  return document, skipped or {}
end

-- ---------------------------------------------------------------- writing
local function program_of(network)
  local why = network.from and network.from.why
  why = why and ': ' .. why or ''
  return Format.program(network) or S.fail('this network is no circuit%s', why)
end

-- for what holds one circuit in a file
local function one_circuit(name)
  return function(document)
    if #document.networks == 1 then return require_tenkz(name).write(program_of(document.networks[1])) end
    S.fail('there are %d pictures; choose one with  --picture=1', #document.networks)
  end
end

-- the proofs of a document as theorems, or if there are none its circuits as definitions
local function write_lean(document)
  if document.proofs then
    if not document.from then
      S.fail 'Lean needs the equations of the proofs, which are only in the  .tex'
    end
    return require_tenkz('lean').document(document.from.source, document.from.copies)
  end
  local Moments = require_tenkz 'moments'
  local out = { Moments.HEAD }
  for k, n in ipairs(document.networks) do out[k + 1] = Moments.write(program_of(n), 'circuit' .. k) end
  return table.concat(out, '\n')
end

-- a network as a picture:  { command =, opt =, body = }
function Exchange.picture(network)
  return (Format.program(network) or require_tenkz('draft').of(network)):picture()
end

-- the source of a picture for every network
local function codes(document)
  local out = {}
  for k, n in ipairs(document.networks) do
    local p = n.from and n.from.picture or Exchange.picture(n)
    out[k] = ('%s[%s]{\n  %s }'):format(p.command, p.opt, S.trim(p.body))
  end
  return out
end

local function write_tex(document) return table.concat(codes(document), '\n\n') .. '\n' end

-- the source whose declarations its pictures need; nothing if it is no TeX file
local function source_of(document) return document.from and document.from.source end

-- one image for every network
local function write_svg(document)
  local Svg, told = require_tenkz 'svg', {}
  for k, n in ipairs(document.networks) do told[k] = Svg.tell(n) end
  return Svg.render(codes(document), told, source_of(document))
end

local function write_tikz(document)
  return require_tenkz('tikz').render(codes(document), source_of(document))
end

local WRITE = {
  tex = write_tex, json = Format.write, svg = write_svg, tikz = write_tikz, lean = write_lean,
  qasm = one_circuit 'qasm', stim = one_circuit 'stim',
}

-- A text, or a list of them for what holds one picture in a file.
function Exchange.write(document, kind)
  local write = WRITE[kind] or S.fail('nothing is written as  %s , only  %s', kind,
    table.concat(S.sorted(WRITE), '  '))
  return write(document)
end

return Exchange
