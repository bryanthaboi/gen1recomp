-- Daily outbreaks and the friendship gained by walking and in battle.
-- BLACK_ROM reads the real routes and gate messages.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black outbreaks and friendship")
local Friendship=require("src.core.game5.Friendship")
local Outbreak=require("src.core.game5.field.Outbreak")
local Repel=require("src.core.game5.Repel")
local Random=require("src.core.game5.battle.Random")
local rolls
Random.dice=function(low,high)
  if rolls and #rolls>0 then return table.remove(rolls,1) end
  return high and low or 1
end
package.loaded["src.core.game5.Friendship"],package.loaded["src.core.game5.field.Outbreak"]=nil,nil
Friendship=require("src.core.game5.Friendship")
Outbreak=require("src.core.game5.field.Outbreak")

do
  local g={player={map="here",party={}},battle={data={personal=function() return {friendship=70} end}},
    field={zone=function() return {id=317,place=14} end}}
  local party=g.player.party
  party[1]={id=1,friendship=99}
  party[2]={id=1,friendship=200}
  party[3]={id=1,friendship=150,ball=11,item=218,metLocation=14}
  party[4]={id=1,egg=true,friendship=9}
  party[5]={id=1}
  local s={}
  for _=1,127 do Friendship.step(g,s) end
  T.eq(party[1].friendship,99,"128 steps are needed")
  Friendship.step(g,s)
  T.eq(party[1].friendship,101,"low friendship gains two")
  T.eq(party[2].friendship,201,"high friendship gains one")
  T.eq(party[3].friendship,156,"ball, place and bell")
  T.eq(party[4].friendship,9,"eggs keep their cycles")
  T.eq(party[5].friendship,72,"species friendship")
  T.eq(s.friendSteps,0,"the count starts again")
  rolls={1,0,0,0}
  s.friendSteps=127
  Friendship.step(g,s)
  T.eq(party[1].friendship,101,"half of the rolls do nothing")
  rolls=nil
  Friendship.fought(g,2)
  T.eq(party[2].friendship,202,"ordinary Trainers change nothing")
  Friendship.fought(g,10)
  T.eq(party[2].friendship,205,"a Gym Leader adds three")
  Friendship.fought(g,89)
  T.eq(party[1].friendship,109,"the Champion counts too")
end

do
  local row={"\61\1\83\0\0\15\55\0"}
  local cart={archive=function() return {member=function() return row[1] end} end}
  local g={cart=cart,player={map="here",flags={},services={outbreak=0},party={{hp=1,level=30}}},
    field={zone=function() return {id=317} end},battle={data={wildSlot=function() return 504,20,0 end}}}
  local function meet(method,...)
    rolls={...}
    local options={method=method}
    return Repel.allow(g,options),options
  end
  local _,o=meet(1,0)
  T.eq(o.species,nil,"none before the Hall of Fame")
  g.player.flags[0x960]=true
  _,o=meet(1,400,42)
  T.eq(o.species,83,"outbreak species")
  T.eq(o.level,42,"outbreak level")
  _,o=meet(1,401)
  T.eq(o.species,nil,"the usual table for the rest")
  _,o=meet(2,0)
  T.eq(o.species,nil,"dark grass keeps its table")
  g.player.repelSteps=5
  local ok=meet(1,0,29)
  T.check(not ok,"Repel stops a low level")
  ok,o=meet(1,0,30)
  T.check(ok and o.species==83,"Repel lets the same level through")
  T.eq(Outbreak.announced(cart,g.player),317,"route in the news")
  row[1]="\89\1\197\1\0\15\55\0"
  g.player.season=4
  T.eq(Outbreak.announced(cart,g.player),nil,"no winter news from zone 345")
  g.player.season=1
  T.eq(Outbreak.announced(cart,g.player),345,"spring news from zone 345")
  rolls=nil
  local s={}
  rolls={16}
  Outbreak.daily(s)
  T.eq(s.outbreak,16,"last row")
  rolls=nil
end

local path=os.getenv("BLACK_ROM")
local file=path and io.open(path,"rb")
if not file then T.finish() return end
local rom=file:read("*a") file:close()
local cart=require("src.import.gen5.Cart").open(rom)
local field=require("src.core.game5.Field").new(cart)
local text=require("src.core.game5.Text").new(cart)
local Data=require("src.core.game5.battle.Data").new(cart)
local p={flags={[0x960]=true},services={},season=1,map="zone:91"}
package.loaded["src.core.game5.field.GateBoard"]=nil
local GateBoard=require("src.core.game5.field.GateBoard")
local seen={}
for i=0,Outbreak.rows-1 do
  p.services.outbreak=i
  local row=Outbreak.current(cart,p)
  local zone=field:zone(field:mapName(row.zone))
  T.check(zone.encounter and Data:wildSlot(1,zone.encounter,1,1),"route "..i.." has grass")
  T.check(not seen[row.zone] and Data:personal(row.species,row.form),"its own species")
  seen[row.zone]=true
  T.eq(row.low..row.high,"1555","levels")
  local list=GateBoard.messages(field,p,text)
  T.check(list[1]:find("outbreak at "..text:get(89,zone.place),1,true),"news of "..row.zone)
end
T.eq(#GateBoard.messages(field,{flags={},map="zone:91",services={}},text),6,"no news before the Hall of Fame")
T.finish()
