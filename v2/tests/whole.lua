-- What holds of every document and of every proof, also where something is not known.
--
--   writing    a document is not changed by it: whatever is written before, a file is the same
--   changes    the checker says something of every picture of a proof, whichever step it cannot check
--   Lean       a proof that has no translation is left out with a reason, and the others are there
--
--   texlua tests/whole.lua 2 3     the second third of the documents
kpse.set_program_name 'lualatex'
loadfile 'tex/tenkz2.lua' 'tex/tenkz2.lua'
local Source, Exchange, C = require_tenkz 'source', require_tenkz 'exchange', require_tenkz 'check'

local files = { 'tests/right.tex', 'tests/braids.tex', 'tests/wrong.tex' }
for name in lfs.dir 'examples' do if name:match '%.tex$' then files[#files + 1] = 'examples/' .. name end end
table.sort(files)
local bad, count = {}, { writing = 0, changes = 0, Lean = 0 }
local function expect(good, what, ...)
  count[what] = count[what] + 1
  if not good then bad[#bad + 1] = what .. ': ' .. string.format(...) end
end

local function writing(file)
  local document, first = Exchange.open(file), {}
  for _, kind in ipairs { 'tex', 'json', 'tex', 'json' } do
    local text = Exchange.write(document, kind)
    first[kind] = first[kind] or text
    expect(text == first[kind], 'writing', '%s as %s is another file the second time', file, kind)
  end
end

-- the text with nothing cited in the k-th step; all steps as they are for 0
local function without_reason(text, k)
  local n = 0
  return (text:gsub('(\\by%s*)%b{}', function(by)
    n = n + 1
    return n == k and by .. '{}' or nil
  end))
end

local function changes(file, source, equations)
  for _, proof in ipairs(source:proofs()) do
    for k = file == 'tests/wrong.tex' and 1 or 0, #proof.steps do      -- there a search takes long
      local text = without_reason(source.text:sub(proof.first, proof.last), k)
      local last, before = text:match '.*()\\by', 0
      for _, p in ipairs(Source.pictures_in(Source.formula(source.world, text))) do
        if p.at < last then before = before + 1 end
      end
      local _, found = C.proof(source.world, equations, text)
      expect(#found == before, 'changes', '%s:%d without the reason of step %d: %d of %d pictures', file,
             proof.line, k, #found, before)
    end
  end
end

local share, shares = tonumber(arg[1]) or 1, tonumber(arg[2]) or 1
for k, file in ipairs(files) do if k % shares == share % shares then
  local source = Source.open(file)
  writing(file)
  changes(file, source, (source:equations()))
  local ok, e = pcall(require_tenkz 'lean'.document, source, 0)
  expect(ok, 'Lean', '%s: %s', file, e)
end end
for i = 1, math.min(#bad, 10) do print(bad[i]) end
print(('whole: %d files written, %d proofs, Lean for %d documents, %d wrong'):format(count.writing, count.changes,
  count.Lean, #bad))
os.exit(#bad == 0)
