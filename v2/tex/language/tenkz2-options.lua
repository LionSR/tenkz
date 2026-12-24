-- tenkz2, options of a picture:  \tn[plane, gap=2, bond[red], trace]{...}
--
--   given   .opt[word]     their values
--           .st            how it looks: theme and picture together, see theme
--           .spaced        the picture itself says how large its gaps are
--           .V             the axis of the rows: 3 seen from the side, 2 from above
--           .time          which way it is read, see time
--           .env           the variables of  let=
local S = require_tenkz 'syntax'
local Space = require_tenkz 'space'
local Number = require_tenkz 'number'
local W = require_tenkz 'world'
local Theme = require_tenkz 'theme'
local Time = require_tenkz 'time'
local Options = {}

-- The words and the pattern of their values.  The numbers of a theme and the sides, with the labels of the
-- open legs there, are options too.
local AXES = '^[xyz]+$'
local PICTURE = { plane = '^xy$', empty = '^wire$', closed = '^$', change = '^none$',
                  trace = AXES, periodic = AXES }
for word in ('type shape scope axis view map time draw theme title caption let coarse legs'):gmatch '%a+' do
  PICTURE[word] = '.'
end
-- for the test that no word has two meanings
Options.PICTURE = PICTURE
local ALONE = { trace = 'x', periodic = 'x', closed = '' }       -- the values that go without saying

local function value_of(o)
  local value = o.value or ALONE[o.key]
  if not value or not value:find(PICTURE[o.key]) then
    S.fail('the option  %s  of a picture has no value  %s', o.key, o.value or '')
  end
  return value
end

-- the options of a picture, which stand behind those of all pictures
function Options.of(world, text)
  local opt, spaced = {}, false
  local given = S.options(text)
  for _, o in ipairs(given) do
    if o.key == 'theme' then opt.theme = o.value end
    spaced = spaced or o.key == 'gap'
  end
  local st = Theme.looks(world, opt.theme or world.theme or 'soft')
  for _, o in ipairs(W.options(world, given)) do
    if not (o.style or PICTURE[o.key] or Theme.NUMBER[o.key] or Space.DIR[o.key]) then
      S.unknown('option of a picture', o.key, world.layouts, PICTURE, Theme.NUMBER, Space.DIR)
    end
    if not o.style then opt[o.key] = PICTURE[o.key] and value_of(o) or o.value end
    if o.style or st[o.key] or Theme.NUMBER[o.key] then Theme.set(world, st, o) end
  end
  local V = opt.plane and 2 or 3
  return { opt = opt, st = st, spaced = spaced, V = V, time = Time.new(opt.time or 'right', V),
           env = opt.let and Number.define(opt.let) }
end

return Options
