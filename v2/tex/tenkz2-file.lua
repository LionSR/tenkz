-- tenkz2, files:  \tninput{bell.stim}  is the picture of what is in the file.
local S = require_tenkz 'syntax'
local Language = require_tenkz 'language'
local KINDS = { stim = true, qasm = true, json = true }

local function text_of(name)
  local f = io.open(name) or io.open(kpse.find_file(name, 'tex') or name)
  if not f then S.fail('there is no file  %s', name) end
  local text = f:read 'a'
  f:close()
  return text
end

Language.finder('file', 'picture', function(body, given)
  local name = S.trim(body)
  local kind = name:match '%.(%w+)$'
  if not KINDS[kind] then S.fail('%s  is no  .stim .qasm .json', name) end
  local Exchange = require_tenkz 'exchange'
  local networks = Exchange.read(text_of(name), kind).networks
  local one = networks[tonumber(given.picture or 1)]
  if not one then S.fail('there is no picture  %s  in  %s', given.picture, name) end
  return Exchange.picture(one)
end)
