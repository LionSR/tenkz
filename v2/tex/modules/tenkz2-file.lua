-- tenkz2, files:  \tninput{bell.stim}  is the picture of what is in the file.
local S = require_tenkz 'syntax'
local Language = require_tenkz 'language'
local KINDS = S.set 'stim qasm json'

Language.finder('file', 'picture', function(body, given, world)
  local name = S.trim(body)
  if not KINDS[name:match '%.(%w+)$'] then S.fail('%s  is no  .stim .qasm .json', name) end
  local Exchange = require_tenkz 'exchange'
  local networks = Exchange.open(name:match '^/' and name or world.folder .. name).networks
  local one = networks[tonumber(given.picture or 1)]
  if not one then S.fail('there is no picture  %s  in  %s', given.picture, name) end
  return Exchange.picture(one)
end)
