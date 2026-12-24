#!/usr/bin/env texlua
-- tn: tensor networks from the command line.  Without a command it lists all commands.
--
--   command   .name .usage .help      what the list of commands says, with a line for every flag
--             .run(args, flags)       returns false if the program is to fail
kpse.set_program_name('lualatex')
local here = arg[0]:match('^(.*/)') or ''
local T = dofile(here .. 'tenkz2.lua')
local S = require_tenkz 'syntax'
local N = require_tenkz 'net'
local Source = require_tenkz 'source'
local C = require_tenkz 'check'
local Language = require_tenkz 'language'

-- ---------------------------------------------------------------- check
local SIGN = { ok = '✓', wrong = '✗', unchecked = '·' }

-- the remark behind a step
local function remark(result)
  local out, counts = {}, result.rewrites and table.concat(result.rewrites, '/')
  if counts then out[1] = counts == '0' and 'the same network' or 'rewritings: ' .. counts end
  if result.why ~= '' then out[#out + 1] = result.why end
  return table.concat(out, '; ')
end

local function print_proof(file, proof, count)
  print(('%s: proof at line %d'):format(file, proof.line))
  for k, step in ipairs(proof.steps) do
    local reason = step.reason ~= '' and step.reason:gsub('%s+', ' ') or '(isotopy)'
    print(('  %s step %d  %s   %s'):format(SIGN[step.status], k, reason, remark(step)))
    count[step.status] = count[step.status] + 1
  end
end

local function check(files, flags)
  local good = true
  for _, file in ipairs(files) do
    local proofs, equations = C.check(T, Source.load(file))
    local count = { ok = 0, wrong = 0, unchecked = 0 }
    if flags.equations then for _, e in ipairs(equations) do print('equation ' .. e.label) end end
    for _, proof in ipairs(proofs) do print_proof(file, proof, count) end
    print(('%d verified, %d wrong, %d not checked'):format(count.ok, count.wrong, count.unchecked))
    if count.wrong > 0 or flags.strict and count.unchecked > 0 then good = false end
  end
  return good
end

-- ---------------------------------------------------------------- code
-- the parameters of a stabilizer code, if a picture shows one, and its logical operators; false if two
-- checks do not commute or if an operator is not what its name says
local function print_code(w, file, picture)
  local ok, net = pcall(N.elaborate, w, picture)
  if not ok then return true end                   -- not every \tn in a source is a picture
  local c = require_tenkz('code').read(net)
  if not c then return true end
  local names, wrong = require_tenkz('logical').operators(net, c)
  local bad = table.move(wrong, 1, #wrong, #c.clashes + 1, c.clashes)
  local good = 'all checks commute' .. (#names > 0 and ', logical: ' .. table.concat(names, ', ') or '')
  print(('%s:%d  [[%d,%d]]  %s'):format(file, picture.line, c.n, c.k, bad[1] or good))
  for i = 2, #bad do print('    ' .. bad[i]) end
  return #bad == 0
end

local function code(files)
  local good = true
  for _, file in ipairs(files) do
    local src = Source.load(file)
    local w = T.fresh(src)
    for _, picture in ipairs(Source.pictures(w, src)) do good = print_code(w, file, picture) and good end
  end
  return good
end

-- ---------------------------------------------------------------- lean and json
local function lean(args)
  io.write(require_tenkz('lean').document(T, Source.load(args[1]), tonumber(args[2] or 0)))
end

local function json(args)
  local X = require_tenkz 'export'
  print(X.json(X.chains(T, Source.load(args[1]), tonumber(args[2] or 0))))
end

-- ---------------------------------------------------------------- show and text
-- the pictures of a formula on the command line; without a command it is the text of a  \tn
local function pictures(args)
  local w = T.fresh('')
  local list = Source.pictures(w, args[1])
  if #list == 0 then list[1] = { command = '\\tn', opt = '', body = args[1] } end
  return list, w
end

-- what a picture means: its tensors and wires
local function show(args)
  local list, w = pictures(args)
  for _, picture in ipairs(list) do
    local G = C.build(w, picture)
    for v = 1, G.n do print(('tensor %d  %s'):format(v, G:tensor(v))) end
    for _, wire in ipairs(G:wires()) do print(('wire  %s -- %s'):format(wire[1], wire[2])) end
  end
end

-- the text that the compiler reads
local function text(args)
  local list, w = pictures(args)
  for _, picture in ipairs(list) do
    print(('\\tn[%s]{\n  %s }'):format(Language.translate(w, picture)))
  end
end

-- ---------------------------------------------------------------- the command line
local COMMANDS = {
  { name = 'check', run = check, usage = 'FILE.tex ...', help = {
    'verify every step of the proofs in pictures',
    '--strict     fail also if a step is not checked',
    '--equations  list the equations that can be cited' } },
  { name = 'code', run = code, usage = 'FILE.tex ...', help = {
    'print [[n,k]] of every stabilizer code; fail if two of its checks do not commute',
    'or if a line named \\bar X or \\bar Z is no logical operator' } },
  { name = 'lean', run = lean, usage = 'FILE.tex [COPIES]', help = {
    'write the proofs as theorems of Lean, with COPIES more copies in place of dots' } },
  { name = 'json', run = json, usage = 'FILE.tex [COPIES]', help = {
    'print the networks of all pictures of the proofs, with COPIES more copies in place of dots' } },
  { name = 'show', run = show, usage = "'\\tn{ V & A & V^\\dagger }'", help = {
    'print the tensors and wires of a picture of any language' } },
  { name = 'text', run = text, usage = "'\\braid{ s_1 s_2 }'", help = {
    'print a picture of any language as rows and lines, the text of \\tn' } },
}

local function usage()
  print('usage: tn COMMAND ...')
  for _, command in ipairs(COMMANDS) do
    print('  tn ' .. command.name .. ' ' .. command.usage)
    for _, line in ipairs(command.help) do print('      ' .. line) end
  end
end

local function main(name, ...)
  local args, flags = {}, {}
  for _, a in ipairs { ... } do
    if a:sub(1, 2) == '--' then flags[a:sub(3)] = true else args[#args + 1] = a end
  end
  for _, command in ipairs(COMMANDS) do if command.name == name then
    if #args == 0 then break end
    local ok, good = pcall(command.run, args, flags)
    if ok then return good == false and 1 or 0 end
    io.stderr:write('tn: ', type(good) == 'table' and good.tenkz or good, '\n')
    return 1
  end end
  usage()
  return 2
end

os.exit(main(table.unpack(arg)))
