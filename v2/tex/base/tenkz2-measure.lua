-- tenkz2, measures: the proportions of a picture that no theme changes, in em unless it says
-- otherwise.  A number that is not here follows from these, from the theme or from the network.
return {
  axis = .25,                  -- the height of the axis of a formula above its line
  step = 1.5,                  -- of coordinates, at least,
  point = 1,                   -- and between the closest two points, if no gap is given
  -- lines
  cross = .55, further = .4,   -- the length of a cell in which wires change their columns, and what
                               -- it is longer for each column; fractions of the size of a tensor
  double = .16,                -- the width of a double line, inside
  arch = .85,                  -- how deep an arch may reach into its cell, a fraction of its height
  gap = .2,                    -- on either side of a wire that passes over another one
  touch = .3,                  -- two wires that cross this close to an end only touch
  cap = .62,                   -- how far a small tensor at an open leg is from the site of the leg; in sites
  arrow = .25,                 -- how much longer a leg with an arrow is
  past = .8,                   -- how far a string goes on behind the last wire it crosses
  past_loop = .35,             -- and an open leg behind the loop of a trace,
  past_line = .5,              -- behind a line that passes over it or under it
  bend = 1.3,                  -- the radius of the corners of a string,
  loop = .55,                  -- of the loop of a trace,
  detour = .32,                -- and of a wire that goes around its own tensors
  beside = .42,                -- how far from them it runs
  equal = .1,                  -- two pieces of a string whose lengths differ by less are equally long
  end_text = .55,              -- how far from a tensor the text of that end of a wire stands
  name = .12,                  -- where the name of a closed string stands; a fraction of its length
  apart = .1,                  -- two things on a wire that are closer get equal gaps,
  margin = .02,                -- and none is closer to its end; fractions of its length
  veil = .2,                   -- a line this close to the site of a tensor lies on it; in sites

  cell = {
    air = .72,                 -- beside a label in its tensor, on both sides together
    corner = .3,               -- the same where a high label reaches into the corners of a round one
    round = .13,               -- between a label and the circle in which it stands
    ink = .1,                 -- and between it and the sides of a polygon
    script = .05,              -- what TeX leaves empty behind an index
    lid = .1,                  -- above and below it, each
    raise = .4,                -- a line of labels stands on their nuclei, moved this far to the middle
                               -- of the whole label
    words = .7,                -- above and below words in a tensor, together
    text = .3, line = .2,      -- beside and above a text of its own
    name = .3, names = .5,     -- between a leg and its name in the tensor, and between two such names
    usual = 1.2,               -- a tensor that would be wider by less than this factor has the usual size,
    far = 1.7,                 -- and polygons whose widths differ by less than this one are equally wide
    dots = .45, vdots = 1.2,   -- the height of a cell with dots
    drop = .25, vdrop = .45,   -- how far below its middle the dots stand
    curved = .8,               -- a cell with bent wires, a fraction of the size of a tensor
  },
  grid = {                     -- the lines of a table
    empty = .7,                -- a column without tensors
    upright = .5,              -- a column that is a wire, of the size of a tensor
    row = .95,                 -- the gap between rows, a fraction of that between columns
    cup = .3,                  -- the gap to a cup
    turn = 1.7,                -- the radius of a cup is at most this
    label = .5,                -- beside the label of a wire
    wire = .65,                -- the least gap for a tensor on a wire
    small = .3,                -- and beside it, if it is small
    matrix = .6,               -- beside a matrix in a cup
  },
  layer = {                    -- layers of a stack
    lean = .15,                -- between the rows of two layers, side by side
    rows = .1,                 -- between the rows of one layer, a fraction of the size of a tensor
    plane = .9, side = 1.35,   -- between two layers seen from above and from the side: times the gap
    clear = .5,                -- and between whole layers one above the other
    depth = { .38, .26 },      -- how the axis from front to back looks in a solid of points
    fan = .6,                  -- a leg from the middle leaves the tensor by this fraction of its size
  },
  trace = {
    outer = .55, inner = .38,  -- from the rows to a loop, on the outside and between two rows
    ahead = .75,               -- from the last tensor to the turn of a loop
  },
  region = {
    pad = .28, tight = .46,    -- around the tensors in it, but at most this fraction of the gap
    site = .25, least = .7,    -- half the room of a place between sites, and the least room of a line;
                               -- fractions of the size of a tensor
    slanted = .36,             -- around the sites in a plane that is seen from the side; in sites
    ellipse = .62,             -- half an axis of an ellipse, a fraction of the width
  },
  full = 70, band = 30, ribbon = 17,   -- percent of a colour in a thing that is full of it, a band, ...
  clear = .5,                  -- the opacity of a thing through which one sees others
  text = {                     -- from a point to a text
    air = .3,                  -- between two texts, and around a name in its face
    apart = .12,               -- between two tensors that stand at coordinates
    above = .15, below = .17, beside = .14, corner = { .16, .18 },
    high = .46,                -- letters below a point have at least this height, so that they align
    mark = { ['>'] = .06, ['<'] = .06, ['/'] = .16 },   -- farther from a wire with such a mark
    label = -.06,              -- what the label of a dot is closer by
    heading = .15,             -- from the picture to its title and its caption
    letter = .5,               -- from a tensor to a letter in the corner of a face
    band = .35,                -- from the end of a band, whose half width is .475
  },
  brace = { high = .3, span = .05, off = .16, air = .08 },
}
