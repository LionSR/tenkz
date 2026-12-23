#!/usr/bin/env texlua
-- tn: tensor networks from the command line.
--   tn check paper.tex            verify every step of the graphical proofs
--      --strict                   also fail when a step is not checked
--   tn code  paper.tex            [[n,k]] and commutation of the checks of every drawn code
--   tn show  'V & A & V^\dagger'  print the network behind a picture
kpse.set_program_name('lualatex')
local here = arg[0]:match('^(.*/)') or ''
local T = dofile(here .. 'tenkz2.lua')
local C = require_tenkz 'check'
local command = table.remove(arg, 1)
local flags, files = {}, {}
for _, a in ipairs(arg) do if a:sub(1, 2) == '--' then flags[a:sub(3)] = true else files[#files + 1] = a end end

if command == 'check' then
  local wrong = false
  for _, file in ipairs(files) do
    local report, rules = C.check(T, C.load(T, file))
    local sign, count = { ok = '✓', wrong = '✗', unchecked = '·' }, { ok = 0, wrong = 0, unchecked = 0 }
    if flags.rules then print('rules: ' .. table.concat(rules, ', ')) end
    for _, p in ipairs(report) do
      print(('%s: proof at line %d'):format(file, p.line))
      for k, s in ipairs(p.steps) do
        count[s.status] = count[s.status] + 1
        local n = s.rewrites and table.concat(s.rewrites, '/')
        local note = n == '0' and 'the same network' or n and n .. ' rewrites' or ''
        if s.why ~= '' then note = note .. (note ~= '' and '; ' or '') .. s.why end
        print(('  %s step %d  %s   %s'):format(sign[s.status], k, s.reason ~= '' and s.reason or '(isotopy)', note))
      end
    end
    print(('%d verified, %d wrong, %d not checked'):format(count.ok, count.wrong, count.unchecked))
    wrong = wrong or count.wrong > 0 or flags.strict and count.unchecked > 0
  end
  os.exit(wrong and 1 or 0)
elseif command == 'json' then              -- all pictures of all proofs, as networks
  print(require_tenkz('export').json(require_tenkz('export').chains(T, C.load(T, files[1]), tonumber(files[2] or 0))))
elseif command == 'code' then              -- pictures with checks, as stabilizer codes
  local Q, N, wrong = require_tenkz 'code', require_tenkz 'net', false
  for _, file in ipairs(files) do
    local src = C.load(T, file)
    local w = T.fresh(src)
    for _, x in ipairs(C.pictures(src)) do
      local ok, net = pcall(N.elaborate, w, x.opt, x.body)
      if ok then
        local n, k, bad = Q.parameters(net)
        if n then
          print(('%s:%d  [[%d,%d]]  %s'):format(file, x.line, n, k, #bad == 0 and 'all checks commute' or #bad .. ' pairs of checks do not commute'))
          wrong = wrong or #bad > 0
        end
      end
    end
  end
  os.exit(wrong and 1 or 0)
elseif command == 'lean' then              -- every proof as a Lean theorem with its proof
  io.write(require_tenkz('lean').document(T, C.load(T, files[1]), tonumber(files[2] or 0)))
elseif command == 'show' then
  local w = T.fresh('')
  local opt, body = '', files[1]
  if files[2] then opt, body = files[1], files[2] end
  local ok, G = pcall(function() return C.build(w, { opt = opt, body = body }) end)
  if not ok then print(type(G) == 'table' and G.tenkz or G); os.exit(1) end
  for v = 1, G.n do print(('tensor %d  %s'):format(v, S and '' or require_tenkz('syntax').key(G.label[v]))) end
  local list = {}
  for a, b in pairs(G.mate) do if a < b then list[#list + 1] = ('wire  %s -- %s'):format(a, b) end end
  table.sort(list); print(table.concat(list, '\n'))
else
  print('usage: tn check FILE.tex ...'); os.exit(2)
end
