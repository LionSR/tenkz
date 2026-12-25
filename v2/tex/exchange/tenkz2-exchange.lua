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
--   network .from    .picture  as it is written

-- The network of a picture; a circuit is read as one if it is one.
local function network(picture, copies)
  local net, why = N.elaborate(picture, copies), nil
  if net.scope == 'circuit' then
    local ok, program = pcall(History.of, net)
    if ok then return Format.of_program(program) end
    why = S.reason(program)
  end
  local out = Format.of_graph(Graph.of(net), net.V)
  out.why = why
  return out
end

-- the pictures on the sides of a proof
local function pictures_of(proof)
  local out = Source.pictures_in(proof.steps[1].before)
  for _, step in ipairs(proof.steps) do
    for _, picture in ipairs(Source.pictures_in(step.after)) do out[#out + 1] = picture end
  end
  return out
end

-- The pictures of a source in their order, and the chains of its proofs.  In place of dots there are some
-- copies  more of what stands beside them.  Returns the document, and the pictures that are no network.
local function open_tex(path, copies)
  local source, networks, chains, skipped = Source.open(path), {}, {}, {}
  local proofs, all = source:proofs(), {}
  for _, picture in ipairs(source:pictures()) do
    local inside = false
    for _, p in ipairs(proofs) do inside = inside or p.first <= picture.at and picture.at <= p.last end
    if not inside then all[#all + 1] = { picture, picture.line } end
  end
  for i, proof in ipairs(proofs) do
    chains[i] = {}
    for _, picture in ipairs(pictures_of(proof)) do all[#all + 1] = { picture, proof.line, chains[i] } end
  end
  table.sort(all, function(a, b) return a[1].at < b[1].at end)
  for _, one in ipairs(all) do
    local picture, line, chain = table.unpack(one)
    local ok, result = pcall(network, picture, copies)
    if ok then
      result.line, result.from, networks[#networks + 1] = line, { picture = picture }, result
      if chain then chain[#chain + 1] = #networks end
    else skipped[#skipped + 1] = { line = line, why = S.reason(result) } end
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

-- For every network the declarations that it needs and none before it, and the source of its picture;
-- known  of them stand somewhere else.
local function codes(document, known)
  local out = {}
  for k, n in ipairs(document.networks) do
    local p = n.from and n.from.picture or Exchange.picture(n)
    local said = p.world and p.world.said or {}
    local code = ('%s[%s]{\n  %s }'):format(p.command, p.opt, S.trim(p.body))
    out[k] = { table.concat(said, '\n', known + 1), code }
    known = math.max(known, #said)
  end
  return out
end

local function write_tex(document)
  local out = {}
  for k, code in ipairs(codes(document, 0)) do
    out[k] = code[1] ~= '' and table.concat(code, '\n') or code[2]
  end
  return table.concat(out, '\n\n') .. '\n'
end

-- the same for TeX, and the document that they are from, see press
local function pages(document)
  local source = document.from and document.from.source
  if not source then return codes(document, 0), { folder = '' } end
  local world, preamble = source:preamble()
  return codes(document, #world.said), { folder = world.folder, preamble = preamble }
end

-- one image for every network
local function write_svg(document)
  local Svg, told, pictures, from = require_tenkz 'svg', {}, pages(document)
  for k, n in ipairs(document.networks) do told[k] = Svg.tell(n) end
  return Svg.render(pictures, told, from)
end

local function write_tikz(document) return require_tenkz('tikz').render(pages(document)) end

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
