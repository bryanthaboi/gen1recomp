local Field = require("src.core.game5.Field")
local Profile = {}

function Profile.new()
  local map,x,y,dir = Field.start()
  return {engine="game5", version="black", schema=1, map=map, x=x, y=y, dir=dir,
    money=3000, trainerId=math.random(0,65535), speed=2, mono=false,
    stage=0, gender="boy", name="", party={}, balls=0, potions=0, seen={}, playtime=0}
end

local function integer(x,low,high)
  return type(x)=="number" and x%1==0 and x>=low and x<=high
end

local function nameLength(name)
  return select(2,name:gsub("[^\128-\191]",""))
end

function Profile.valid(p, field, battle)
  if type(p)~="table" or p.version~="black" or p.engine~="game5" or p.schema~=1
      or not integer(p.speed,1,3) or type(p.mono)~="boolean" or not integer(p.money,0,9999999)
      or not integer(p.trainerId,0,65535) or not integer(p.stage,0,5) or type(p.name)~="string" or #p.name<1 or nameLength(p.name)>7
      or (p.gender~="boy" and p.gender~="girl") or type(p.party)~="table"
      or type(p.seen)~="table" or not integer(p.balls,0,5) or not integer(p.potions,0,1)
      or type(p.playtime)~="number" or not (p.playtime>=0 and p.playtime<math.huge)
      or not integer(p.x,0,799) or not integer(p.y,0,767)
      or not ({up=true,down=true,left=true,right=true})[p.dir] then return false end
  if p.stage==0 and (p.starter or #p.party~=0 or p.map~="bedroom") then return false end
  if p.stage>0 and (p.starter~=495 and p.starter~=498 and p.starter~=501) then return false end
  if #p.party>6 or (p.stage<5 and (p.balls>0 or p.map=="route")) then return false end
  local partner, alive = false, false
  for i=1,#p.party do
    local mon = p.party[i]
    if not battle:valid(mon) or mon.nickname and (type(mon.nickname)~="string" or nameLength(mon.nickname)>10) then
      return false
    end
    if mon.id==p.starter then partner = true end
    if mon.hp>0 then alive = true end
  end
  if p.stage>0 and not (partner and alive) then return false end
  local tile = field:tile(p,p.x,p.y)
  return tile=="floor" or tile=="grass"
end

return Profile
