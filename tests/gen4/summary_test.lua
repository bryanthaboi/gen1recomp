-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/summary_test.lua
local T=require("tests.harness").suite("HeartGold summary")
local Screens=require("tests.gen4.support.screens")
local Memo=require("src.core.game4.summary.Memo")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=Screens.love()
local Summary=require("src.core.game4.Summary")
local Roster=require("src.core.game4.battle.Roster")
local press,run=Screens.press,Screens.run
local text=require("src.core.game4.Dialogue").new(cart)

local function party()
  return {{species=155,level=14,moves={33,43,52,98},pid=123456,gender=0,metLocation=126,metLevel=5,metDate="2026-01-02",
      ribbons={["0"]=true,["3"]=true}},
    {species=175,level=1,egg=true,eggCycles=8,eggLocation=2013,eggDate="2026-01-02",pid=7,moves={45}},
    {species=16,level=20,moves={33},pid=77,gender=1,ot="KENYA",otId=1234,otGender=1}}
end
local p={seen={},caught={},name="ETHAN",trainerId=12345,sprite=0,flags={},map=60,party=party()}
Roster.prepare(cart,p)
local heard,closed={},nil
local function open(slot,dual,opts,records)
  local s=Summary.new(cart,p,records or p.party,slot,function(at,changed) closed={at,changed or false} end,opts)
  s.game={dualScreen=dual,screen=function() end}
  s.audio={effect=function(_,id) heard[#heard+1]=id end,cry=function(_,id) heard[#heard+1]="cry"..id end}
  run(s,60)
  s:draw()
  return s
end

-- The memo: words, places and dates come from the cartridge.
local function memo(record)
  local out={}
  for _,line in ipairs(Memo.lines(text,p,record)) do out[#out+1]=line[2] end
  return table.concat(out,"\n")
end
local mine=memo(p.party[1])
T.check(mine:find("NEW BARK",1,true) or mine:find("New Bark",1,true),"where it was met")
T.check(mine:find("5",1,true),"at which level")
local egg=memo(p.party[2])
T.check(egg~=mine and #egg>20,"an Egg has its own")
p.party[2].eggCycles=41
T.check(memo(p.party[2])~=egg,"that tells how long it will take")
p.party[2].eggCycles=8
T.check(memo({species=16,level=5}):find("--",1,true),"dashes for an older save")
T.check(memo({species=155,level=9,isStarter=true})~=memo({species=155,level=9}),"a starter's town is known")
local record={level=7}
Memo.met({map=60},record)
T.eq(record.metLevel,7,"met at its level")
T.check(record.metLocation and record.metDate:match("^%d+%-%d%d%-%d%d$"),"here and today")
local laid={}
Memo.egg(laid)
T.check(laid.eggDate,"the day of an Egg")

for _,dual in ipairs({true,false}) do
  heard={}
  local s=open(1,dual)
  T.same({heard[#heard],s.page},{"cry155",0},"cries on arrival")
  for page=1,2 do
    press(s,"right",10)
    s:draw()
    T.eq(s.page,page,"page "..page)
  end
  press(s,"down",40)
  T.eq(s.slot,3,"skips the Egg on the Ribbon page")
  press(s,"left",10)
  press(s,"left",10)
  press(s,"up",40)
  s:draw()
  T.eq(s.slot,2,"which only has the first page")
  press(s,"right",10)
  T.eq(s.page,0,"and no other")
  press(s,"x",30)
  T.same(closed,{2,false},"closes on the last one shown")
end

-- Two moves change places in the record itself.
local s=open(1,true)
press(s,"right",10)
press(s,"z",40)
press(s,"z",20)
press(s,"down",20)
press(s,"z",20)
s:draw()
T.same(p.party[1].moves,{43,33,52,98},"moves switched")
for _=1,4 do if not s.closed then press(s,"x",30) end end
T.same(closed,{1,true},"and the caller knows")

-- A Box has gaps.
local box={[2]=p.party[3],[30]=p.party[1]}
s=open(2,true,{boxed=true,count=30},box)
press(s,"down",40)
s:draw()
T.eq(s.slot,30,"goes past the empty places")
press(s,"down",40)
T.eq(s.slot,30,"and stops at the end")
-- An event Ribbon says what the event that gave it wanted, for everyone.
local Ribbons=require("src.core.game4.summary.Ribbons")
T.eq(Ribbons.description(0),80,"other Ribbons have their own line")
for number,event in pairs({[25]=0,[27]=2,[73]=7,[79]=13}) do
  T.eq(Ribbons.event(number),event,"Ribbon "..number.." belongs to events")
  T.eq(Ribbons.description(number),146,"which said nothing")
  T.eq(Ribbons.description(number,{[tostring(event)]=30}),176,"or something")
end
T.check(not Ribbons.event(24) and not Ribbons.event(28) and not Ribbons.event(72),"no others do")
local field=require("src.core.game4.Profile").fields.eventRibbons
T.check(field.valid({}) and field.valid({["13"]=255}) and not field.valid({["14"]=1}) and not field.valid({["1"]=256}),
  "the save keeps them")
-- The Ribbon page shows the Performance to those who know the Dome.
do
  local Page=require("src.core.game4.summary.Page")
  local function stars(flag,boxed,juice)
    p.flags["2434"]=flag
    p.party[1].juice=juice
    s=open(1,true,boxed and {boxed=true,count=1} or nil)
    s.page=2
    local seen,kit={},s:kit()
    local sprite=kit.sprite
    kit.sprite=function(self,name,pose,x,y,opts)
      if name=="leaf" then seen[#seen+1]={pose,x,y} end
      return sprite(self,name,pose,x,y,opts)
    end
    Page.upper(s,kit)
    kit.sprite=sprite
    return seen
  end
  T.eq(#stars(nil),0,"nothing before the Dome")
  local seen=stars(true)
  T.check(#seen>=15 and #seen<=25,"stars for all five")
  T.same({seen[1][2],seen[1][3]},{64,48},"from the top left")
  local arrows={}
  for _,v in ipairs(stars(true,false,{70,0,0,0,-60})) do if v[1]>3 then arrows[#arrows+1]=v end end
  T.same(arrows,{{5,80,32},{4,80,64}},"what an Aprijuice does: Speed down, Power up")
  arrows={}
  for _,v in ipairs(stars(true,true,{70,0,0,0,-60})) do if v[1]>3 then arrows[#arrows+1]=v end end
  T.eq(#arrows,0,"but not in a Box")
  p.flags["2434"],p.party[1].juice=nil,nil
end
-- Taps anywhere must not break a page.
for _,dual in ipairs({true,false}) do
  s=open(1,dual)
  for x=8,248,24 do
    for y=8,184,16 do
      if s.closed then s=open(1,dual) end
      Screens.tap(s,x,y,8)
      s:draw()
    end
  end
end
T.finish()
