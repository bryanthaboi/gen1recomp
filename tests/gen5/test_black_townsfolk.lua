-- Residents with commands of their own: collectors, the fishing club,
-- the badge historian and others. BLACK_ROM adds the real events.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black townsfolk")
local C=require("src.core.game5.script.Commands")

local function call(op,g,args,temp)
  local at=0
  local function word() at=at+1 return args[at] end
  local s={g=g,slots={},word=word,read=function(_,id) return temp[id] end,
    write=function(_,id,n) temp[id]=n end,zone={actors={[3]={params={42,0,0}}}}}
  s.value=function() local n=word() return n>=0x4000 and temp[n] or n end
  C[op](s)
  return s
end

do
  local temp={}
  local p={party={{id=495},{id=1,egg=true},{id=504}},badges={},badgeTeams=nil}
  local g={player=p,battle={name=function(_,id) return "#"..id end}}
  call(0x11e,g,{0},temp)
  local s=call(0x11f,g,{0,0x8010},temp)
  T.eq(temp[0x8010],2,"Eggs did not help win the badge")
  T.eq(s.slots[0]..s.slots[1],"#495#504","badge team")
  call(0x11f,g,{5,0x8010},temp)
  T.eq(temp[0x8010],0,"no record for an older badge")
  call(0x79,g,{3,0,0x8011},temp)
  T.eq(temp[0x8011],42,"level of a disguised Foongus")
  p.party[1].metOn={26,12,29}
  call(0x11a,g,{0x8001,0x8002,0x8003,0},temp)
  T.eq(temp[0x8002].."/"..temp[0x8003],"12/29","day of capture")
  call(0x11d,g,{0},temp)
  T.eq(p.favorite.id,495,"favorite Pokémon")
end

local path=os.getenv("BLACK_ROM")
local file=path and io.open(path,"rb")
if not file then T.finish() return end
local rom=file:read("*a") file:close()
local cart=require("src.import.gen5.Cart").open(rom)
local Script=require("src.core.game5.script.Script")
local Inventory=require("src.core.game5.Inventory")
local field=require("src.core.game5.Field").new(cart)
local text=require("src.core.game5.Text").new(cart)
local battle=require("src.core.game5.Battle").new(cart)

local function game(map,pick)
  local p={name="Test",map=map,x=6,y=3,dir="right",stage=6,flags={},vars={},badges={},inventory={},money=0,balls=0,potions=0,
    party={battle.data:mon(495,20)},season=1,trainerId=1,
    services={visited={},claimed={},care={},objects={}}}
  local g=setmetatable({player=p,field=field,text=text,cart=cart,time=0,said={},battle=battle},
    {__index=require("src.core.Game5")})
  g.audio=setmetatable({fanfarePlaying=function() return false end},{__index=function() return function() end end})
  function g:say(line) self.said[#self.said+1]=line end
  function g:ask(line) self.said[#self.said+1]=line return true end
  g.pick=pick
  return g
end
local function drive(g,script,object)
  local thread=coroutine.create(function()
    assert(Script.run(g,field:zone(g.player.map),script,object))
  end)
  g.script=thread
  local pass
  for _=1,2000 do
    local ok,err=coroutine.resume(thread,pass)
    assert(ok,err)
    pass=nil
    if coroutine.status(thread)=="dead" then return end
    g.time=g.time+1
    if g.mode=="bag" then pass=g.pick end
    if g.mode=="walkscene" or g.walkScene then field:clearAnimation() end
  end
  error("event did not end")
end
local function said(g,line)
  for _,text in ipairs(g.said) do if text:find(line,1,true) then return true end end
  return false
end

do
  local id=580
  local g=game("zone:330",id)
  Inventory.add(g.player,id,1)
  drive(g,10470)
  T.eq(g.player.money,25000,"Balm Mushroom price")
  T.eq(Inventory.count(g.player,id),0,"handed over")
  T.check(said(g,"That BalmMushroom of yours"),"item name without an article")
  g=game("zone:330",17)
  Inventory.add(g.player,id,1)
  Inventory.add(g.player,17,1)
  drive(g,10470)
  T.eq(g.player.money,0,"the Maid turns a Potion down")
  T.eq(Inventory.count(g.player,17),1,"and leaves it")
  g=game("zone:330")
  drive(g,10471)
  T.check(said(g,"You don't seem to have it"),"nothing to sell")
end
do
  local g=game("zone:258")
  drive(g,1)
  local species=g.player.vars[0x4113]
  T.check(species and species>0,"catch of the day")
  g.player.party[1]=battle.data:mon(species,20)
  local date=os.date("*t")
  g.player.party[1].metOn={date.year%100,date.month,date.day}
  T.check(battle.data:valid(g.player.party[1]),"capture date can be saved")
  g.player.party[1].metOn={26,13,1}
  T.check(not battle.data:valid(g.player.party[1]),"invalid capture date")
end
do
  local g=game("zone:22")
  drive(g,3)
  T.check(said(g,"I cannot even imagine how it is"),"poet without Decor")
  g=game("zone:49")
  drive(g,4)
  T.check(said(g,"using the C-Gear"),"no Feeling Checks yet")
end
T.finish()
