-- tenkz2, rows: the pictures of a proof stand under each other, and a step moves the tensors on
-- its two sides as little as it can.
--
--   row    .x[id]   how far the tensor from the cell with this id stands behind the left end of
--                   the row; no .x if the row is not a single picture
--   kept   for every step the tensors found again, { id before, id after } , or false (see change)
local Rows = {}

-- how far the row b must move to the right so that its tensors move least on the whole: by the
-- median of what each of them wants, and the tensor further left decides between two of these
local function move(a, b, pairs)
  local want = {}
  for i, p in ipairs(pairs) do want[i] = { by = a[p[1]] - b[p[2]], x = a[p[1]] } end
  table.sort(want, function(p, q) return p.by < q.by or p.by == q.by and p.x < q.x end)
  local low, high = want[(#want + 1) // 2], want[#want // 2 + 1]
  return not low and 0 or low.x <= high.x and low.by or high.by
end

-- the shift of every row; the least one is 0
function Rows.shifts(rows, kept)
  local shifts, least = { 0 }, 0
  for k = 2, #rows do
    local a, b, pairs = rows[k - 1].x, rows[k].x, kept[k - 1]
    shifts[k] = shifts[k - 1] + (a and b and pairs and move(a, b, pairs) or 0)
    least = math.min(least, shifts[k])
  end
  for k, x in ipairs(shifts) do shifts[k] = x - least end
  return shifts
end

return Rows
