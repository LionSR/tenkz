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

-- The pictures of a document, and the chains of its proofs.  In place of dots there are some  copies  more
-- of what stands beside them.  A picture that is no network is left out and named in  .skipped .
local function read_tex(src, T, copies)
  local w, networks, chains, skipped = T.fresh(src), {}, {}, {}
  local function add(picture, line)
    local ok, result = pcall(network, w, picture, copies)
    if ok then
      result.line, result.source, networks[#networks + 1] = line, picture, result
      return #networks
    end
    skipped[#skipped + 1] = { line = line, why = S.reason(result) }
  end
  local proofs = Source.proofs(w, src)
  for _, picture in ipairs(Source.pictures(w, src)) do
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
  document.skipped, document.copies = skipped, copies
  return document
end

-- ---------------------------------------------------------------- reading
local function circuits(name)
  return function(src) return Format.document { Format.of_program(require_tenkz(name).read(src)) } end
end
local READ = { tex = read_tex, json = Format.read, qasm = circuits 'qasm', stim = circuits 'stim' }

-- the document in a text of some kind, the end of the name of its file
function Exchange.read(src, kind, T, copies)
  local read = READ[kind] or S.fail('.%s  is none of  %s', kind, table.concat(S.sorted(READ), '  '))
  return read(src, T, copies or 0)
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
local function write_lean(document, T, src)
  if document.proofs then
    if not src then S.fail 'Lean needs the equations of the proofs, which are only in the  .tex' end
    return require_tenkz('lean').document(T, src, document.copies)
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
local function sources(document)
  local out = {}
  for k, n in ipairs(document.networks) do
    local p = n.source or Exchange.picture(n)
    out[k] = ('%s[%s]{\n  %s }'):format(p.command, p.opt, S.trim(p.body))
  end
  return out
end

local function write_tex(document) return table.concat(sources(document), '\n\n') .. '\n' end

-- one image for every network
local function write_svg(document, T, src)
  local Svg, told = require_tenkz 'svg', {}
  for k, n in ipairs(document.networks) do told[k] = Svg.tell(n) end
  return Svg.render(sources(document), told, src, T.dir ~= '' and T.dir or '.')
end

local function write_tikz(document, T, src)
  return require_tenkz('tikz').render(sources(document), src, T.dir ~= '' and T.dir or '.')
end

-- as data a network is what it means, and not how it was written
local function write_json(document)
  document.skipped, document.copies = nil, nil
  for _, n in ipairs(document.networks) do n.source, n.why = nil, nil end
  return Format.write(document)
end

Exchange.WRITE = {
  tex = write_tex, json = write_json, svg = write_svg, tikz = write_tikz, lean = write_lean,
  qasm = one_circuit 'qasm', stim = one_circuit 'stim',
}

-- A text, or a list of them for what holds one picture in a file.   src  is the text that the document was
-- read from, with its declarations.
function Exchange.write(document, kind, T, src)
  local write = Exchange.WRITE[kind] or S.fail('nothing is written as  %s , only  %s', kind,
    table.concat(S.sorted(Exchange.WRITE), '  '))
  return write(document, T, src)
end

return Exchange
