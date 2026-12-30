-- ARM9 0x0201b850: a change by the current friendship, raised by the
-- Luxury Ball, the place of the meeting and then the Soothe Bell.
local DSHooks=require("src.mods.DSHooks")
local dice=require("src.core.game5.battle.Random").dice
local Friendship={}

local tiers={walk={2,2,1},leader={5,4,3}} -- 0x0209e465 and 0x0209e462
-- 0x0209fee4: classes of kind 2 and 3, and the Champion by number.
local leaders={[10]=true,[11]=true,[12]=true,[19]=true,[20]=true,[21]=true,[22]=true,[23]=true,
  [54]=true,[55]=true,[56]=true,[78]=true,[79]=true,[80]=true,[81]=true,[89]=true}

function Friendship.of(g,mon)
  return mon.friendship or g.battle.data:personal(mon.id,mon.form).friendship
end

-- ARM9 0x0201b7b4 adds an amount that is already known.
function Friendship.change(g,mon,event,gain)
  local now=Friendship.of(g,mon)
  if gain>0 then
    if mon.ball==11 then gain=gain+1 end
    local zone=g.field and g.field.zone and g.field:zone(g.player.map)
    if zone and zone.place and zone.place~=0 and zone.place==mon.metLocation then gain=gain+1 end
    if mon.item==218 then gain=math.floor(gain*150/100) end
  end
  mon.friendship=math.max(0,math.min(255,now+gain))
  DSHooks.befriended(g,mon,event,now,mon.friendship)
end

function Friendship.raise(g,mon,event)
  if mon.egg then return end
  local gains=tiers[event]
  local now=Friendship.of(g,mon)
  Friendship.change(g,mon,event,gains[now<100 and 1 or now<200 and 2 or 3])
end

-- Overlay 21 +0x2c9c, and ARM9 0x0201b7ec for the even odds.
function Friendship.step(g,s)
  s.friendSteps=(s.friendSteps or 0)+1
  if s.friendSteps<128 then return end
  s.friendSteps=0
  for _,mon in ipairs(g.player.party) do
    if dice(0,1)==0 then Friendship.raise(g,mon,"walk") end
  end
end

-- Overlay 93 0x021ba2e4, once at the end of the battle.
function Friendship.fought(g,class)
  if not leaders[class] then return end
  for _,mon in ipairs(g.player.party) do Friendship.raise(g,mon,"leader") end
end

return Friendship
