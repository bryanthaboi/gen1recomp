-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/dex_test.lua
local T=require("tests.harness").suite("HeartGold Pokédex")
local Screens=require("tests.gen4.support.screens")
local Seen=require("src.core.game4.dex.Seen")
local run,press,tap=Screens.run,Screens.press,Screens.tap

local p={}
Seen.see(p,{species=19,gender=1})
Seen.see(p,{species=19,gender=0})
Seen.see(p,{species=19,gender=1})
T.same(p.seenGenders["19"],{1,0},"sexes in the order they were seen")
T.check(p.seen["19"] and not (p.caught and p.caught["19"]),"seen, not caught")
Seen.catch(p,{species=201,form=5,gender=2})
Seen.catch(p,{species=201,form=0,gender=2})
T.same({p.seenForms["201"],p.caughtForms["201"]},{{5,0},{5,0}},"letters of Unown")
Seen.see(p,{species=172,gender=1})
Seen.see(p,{species=172,gender=0,form=1})
T.same(p.seenForms["172"],{1,2},"Pichu's sexes and the spiky ears count as forms")

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=Screens.love()
local Dex=require("src.core.game4.Dex")
local Data=require("src.core.game4.dex.Data")

local heard={}
local audio={effect=function(_,id) heard[#heard+1]=id end,cry=function(_,id) heard[#heard+1]="cry"..id end,
  fadeMusic=function() end}
local function expect(list,name) T.same(heard,list,name);heard={} end
local function player(all)
  local q={name="ETHAN",sprite=0,trainerId=1,flags={},party={},seen={},caught={},settings={1,0,0,0,0,0},map=60,x=1,z=1}
  for id=1,493 do
    if all or id==155 or id==16 or id==161 or id==483 then Seen.see(q,{species=id,gender=id%2}) end
    if all or id==155 then q.caught[tostring(id)]=true end
  end
  q.nationalDex=all
  return q
end
local function open(q,dual)
  Dex.resume=nil
  local closed=0
  local dex=Dex.new(cart,q,function() closed=closed+1 end)
  dex.audio,dex.game=audio,{dualScreen=dual~=false,screen=function() end}
  run(dex,120)
  dex:draw()
  heard={}
  return dex,function() return closed end
end

-- Johto numbers come from the cartridge, and what isn't in them can't be found
-- before the National Pokédex.
local q=player(false)
local data=Data.new(cart,q)
local function listed(national) return data:entries(national,data:search(national,Data.criteria())) end
local johto=listed(false)
T.eq(johto[4],155,"Cyndaquil is number 4 in Johto")
T.eq(johto[10],16,"and Pidgey number 10")
local found=false
for i=1,johto.last do found=found or johto[i]==483 end
T.check(not found,"Dialga has no number in Johto")
T.eq(listed(true)[155],155,"National numbers are the species")

local dex,closed=open(q)
T.eq(dex.national,false,"starts in Johto without the National Pokédex")
press(dex,"x",120)
T.eq(closed(),1,"B leaves")

dex,closed=open(player(true))
T.check(dex.national,"the National Pokédex opens in its own order")
for _,dual in ipairs({true,false}) do
  -- Every button of the list and of each page, on one screen and on two.
  dex=open(player(true),dual)
  for _,key in ipairs({"right","down","l","r","y","c","x","z"}) do
    press(dex,key,40)
    dex:draw()
  end
  T.check(love.draws()>0,"pictures of the list and the entry")
  for x=16,240,32 do
    for y=8,184,16 do
      if dex.closed then dex=open(player(true),dual) end
      tap(dex,x,y,12)
      dex:draw()
    end
  end
end

-- From the list to the pages of a Pokémon, and what a search finds.
dex=open(player(true))
press(dex,"z",120)
press(dex,"z",120)
for i,name in ipairs({"Area","Size","Forms"}) do
  local page=require("src.core.game4.dex."..name).page
  T.check(dex.show==page,"page "..i.." is "..name)
  dex:draw()
  press(dex,"right",60)
end
dex=open(player(true))
press(dex,"y",60)
dex.want.type1=9 -- Fire
press(dex,"escape",180)
dex:draw()
T.eq(dex.results and dex.entries.last,#dex.data:search(true,dex.want),"every match is listed")
T.eq(dex.entries[2],4,"Fire types begin with Charmander")
press(dex,"x",120)
T.check(not dex.results,"back to the whole list")

-- One that was just caught shows its entry and nothing else.
local done=0
heard={}
local entry=Dex.entry(cart,q,16,function() done=done+1 end,{species=16,gender=0})
entry.audio,entry.game=audio,{dualScreen=true,screen=function() end}
for i=1,40 do
  run(entry,10)
  entry:draw()
end
local cried=0
for _,id in ipairs(heard) do if id=="cry16" then cried=cried+1 end end
T.eq(cried,1,"its cry is heard once")
T.eq(done,0,"and the entry waits")
for _=1,4 do if not entry.closed then press(entry,"z",60) end end
T.eq(done,1,"until it is put away")
T.finish()
