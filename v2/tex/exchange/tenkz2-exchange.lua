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
-- The network of a picture; a circuit is read as one if it is one, and else  .why  says why not.
local function network(w, picture, copies)
  local net, why = N.elaborate(w, picture, copies), nil
  if net.scope == 'circuit' then
    local ok, program = pcall(History.of, net)
    if ok then return Format.of_program(program) end
    why = S.reason(program)
  end
  local out = Format.of_graph(Graph.of(net), net.V)
  out.why = why
  return out
end

-- The pictures of a source, and the chains of its proofs.  In place of dots there are some  copies  more
-- of what stands beside them.  A picture that is no network is left out and named in  .skipped .
local function open_tex(path, copies)
  local source, networks, chains, skipped = Source.open(path), {}, {}, {}
  local function add(picture, line)
    local ok, result = pcall(network, source.world, picture, copies)
    if ok then
      result.line, result.source, networks[#networks + 1] = line, picture, result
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
        table.insert(chains[i], add(picture, proof.line))
      end
    end
    add_all(proof.steps[1].before)
    for _, step in ipairs(proof.steps) do add_all(step.after) end
  end
  local document = Format.document(networks, #chains > 0 and chains or nil)
  document.source, document.skipped, document.copies = source, skipped, copies
  return document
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

-- The networks in a file, whose name ends with its kind; without an end it is a TeX file.
--   .networks .proofs    see format
--   .source .copies      of a TeX file: the source, see there, and how many copies stand for its dots
--   .skipped             its pictures that are no network:  { line =, why = }
function Exchange.open(path, copies)
  local kind = path:match '%.(%w+)$' or 'tex'
  local open = OPEN[kind] or S.fail('.%s  is none of  %s', kind, table.concat(S.sorted(OPEN), '  '))
  return open(path, copies or 0)
end

-- ---------------------------------------------------------------- writing
local function program_of(network)
  local why = network.why and ': ' .. network.why or ''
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
    if not document.source then
      S.fail 'Lean needs the equations of the proofs, which are only in the  .tex'
    end
    return require_tenkz('lean').document(document.source, document.copies)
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
    local p = n.source or Exchange.picture(n)
    out[k] = ('%s[%s]{\n  %s }'):format(p.command, p.opt, S.trim(p.body))
  end
  return out
end

local function write_tex(document) return table.concat(codes(document), '\n\n') .. '\n' end

-- one image for every network
local function write_svg(document)
  local Svg, told = require_tenkz 'svg', {}
  for k, n in ipairs(document.networks) do told[k] = Svg.tell(n) end
  return Svg.render(codes(document), told, document.source)
end

local function write_tikz(document)
  return require_tenkz('tikz').render(codes(document), document.source)
end

-- as data a network is what it means, and not how it was written
local function write_json(document)
  document.source, document.skipped, document.copies = nil, nil, nil
  for _, n in ipairs(document.networks) do n.source, n.why = nil, nil end
  return Format.write(document)
end

local WRITE = {
  tex = write_tex, json = write_json, svg = write_svg, tikz = write_tikz, lean = write_lean,
  qasm = one_circuit 'qasm', stim = one_circuit 'stim',
}

-- A text, or a list of them for what holds one picture in a file.
function Exchange.write(document, kind)
  local write = WRITE[kind] or S.fail('nothing is written as  %s , only  %s', kind,
    table.concat(S.sorted(WRITE), '  '))
  return write(document)
end

return Exchange
