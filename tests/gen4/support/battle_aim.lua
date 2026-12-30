-- Puts the cursor of a battle's menus where a test's next press is of use.
local Roster=require("src.core.game4.battle.Roster")
local Targets=require("src.core.game4.battle.Targets")
local Aim={}

-- On the list of the party: that member, or the first that can come in. Two
-- presses then send it out.
function Aim.party(b,index)
  local panel=b.panel
  for i,record in ipairs(b.player.party) do
    if not index and Roster.eligible(record) and not b:isActiveSlot(i) then index=i end
  end
  local place=assert(panel:place(index),"nobody can come in")
  panel.notice=nil
  if panel.page=="shift" and panel.selected==place then return end
  while panel.page~="party" do panel:_close() end
  panel.cursor=place
end

-- On the page of targets: an opponent that still stands.
function Aim.target(b)
  if b.aiming~=8 and b.aiming~=9 then return end
  for slot=2,1,-1 do
    if b.foes[slot] and b.foes[slot].hp>0 then Targets.point(b,2*slot) end
  end
end

return Aim
