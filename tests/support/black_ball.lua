-- Use the battle Bag's Poké Balls pocket and confirm USE. The progress
-- route carries only one page of balls, ordered by item ID.
return function(s,id)
  assert(not s.line,s.line)
  if s.page=="pockets" then return s.cursor==3 and "z" or "right" end
  if s.page=="items" then
    assert(s.pocket==3 and s.sheet==1 and #s.lists[3]<=6)
    for slot,ball in ipairs(s.lists[3]) do
      if ball==id then
        local c=s.cursor
        if slot==c then return "z" end
        if c%2==0 and slot%2==1 then return "left" end
        if c%2==1 and slot%2==0 and s.lists[3][c+1] then return "right" end
        return c<slot and "down" or "up"
      end
    end
    error("missing ball "..id)
  end
  assert(s.page=="details" and s.item==id)
  return "z"
end
