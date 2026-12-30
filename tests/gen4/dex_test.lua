-- Set HEARTGOLD_ROM or SOULSILVER_ROM before running.
local Johto = require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label .. " Pokédex")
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

local cart = Johto.open()
if not cart then T.finish(); return end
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
-- The region filter and the habitat map come from separate archives.
-- Johto lists Caterpie in HeartGold and Weedle in SoulSilver.
local localBug = cart.version == "soulsilver" and 13 or 10
for _, bug in ipairs({10,13}) do
  local habitats = data:areas(bug,1,0)
  T.eq(data.regions:byte(bug+1)%2, bug == localBug and 1 or 0, "Johto filter for species " .. bug)
  T.eq(#habitats, bug == localBug and 4 or 0, "Johto habitats for species " .. bug)
end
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
do
  local silver=cart.version=="soulsilver"
  local Entry=require("src.core.game4.dex.Entry")
  local kit=dex:kit()
  local lines
  local probe={text=kit.text,ui=kit.ui,print=function(_,value,_,y) if y==136 then lines=value end end}
  -- The list passes an explicit language. Registration defaults to English.
  local banks={[0]=810,silver and 804 or 803,806,807,808,809}
  for language=0,5 do
    lines=nil
    Entry.text(dex,probe,249,true,language)
    local expected=kit.text:message(banks[language],249,nil,true)
    T.check(expected and expected~="" and lines==expected,"Lugia description, language "..language)
  end
  T.eq(dex:name(249,0),"ルギア","Japanese name from the cartridge font")
  Entry.text(dex,probe,250,true)
  T.eq(lines,kit.text:message(banks[1],250,nil,true),"newly registered Ho-Oh uses this edition")

  local native,absent=silver and 37 or 58,silver and 58 or 37
  local want=Data.criteria()
  for region=0,1 do
    want.area=region
    local found={}
    for _,id in ipairs(dex.data:search(true,want)) do found[id]=true end
    T.check(found[native] and not found[absent],"Vulpix and Growlithe region filter "..region)
    for time=0,2 do
      local maps={}
      for i,area in ipairs(dex.data:areas(native,time,region)) do maps[i]=area.map end
      T.same(maps,region==0 and {40,41,152} or {15,16},"native locations, region "..region.." time "..time)
      T.eq(#dex.data:areas(absent,time,region),0,"no locations from the other edition")
    end
  end
end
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
press(dex,"escape",400)
dex:draw()
T.eq(dex.results and dex.entries.last,#dex.data:search(true,dex.want),"every match is listed")
T.eq(dex.entries[2],4,"Fire types begin with Charmander")
press(dex,"x",240)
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

-- What is drawn, in order.
local Kit=require("src.core.game4.dex.Kit")
local Font=require("src.core.game4.Font")
local calls={}
local function spy(owner,name,from)
  local real=owner[name]
  owner[name]=function(...)
    calls[#calls+1]={name,select(from,...)}
    return real(...)
  end
end
for _,name in ipairs({"print","sprite","layer","clip"}) do spy(Kit,name,2) end
spy(love.graphics,"setBlendMode",1)
spy(love.graphics,"setColor",1)
local function drawn(screen) calls={};screen:draw();return calls end
local function last(name,test)
  for i=#calls,1,-1 do if calls[i][1]==name and test(calls[i]) then return i,calls[i] end end
end
local function printed(text) return select(2,last("print",function(call) return call[2]==text end)) end

dex=open(player(true))
local before=dex.tick
run(dex,60)
T.eq(dex.tick-before,30,"it moves 30 times a second")

press(dex,"z",120)
drawn(dex)
local rows=0
for _,call in ipairs(calls) do if call[1]=="clip" then rows=math.max(rows,call[3]+call[5]) end end
T.eq(rows,192,"rows go on behind the name")

press(dex,"y",120)
drawn(dex)
local function under(map)
  local bar=last("layer",function(call) return call[2]==4 and call[3]==map end)
  local cursor=last("sprite",function(call) return call[2]=="main" and call[3]==dex.spots[dex.at].anim end)
  return bar and cursor and bar<cursor
end
T.check(under(69),"the cursor is over the buttons of the menu")
T.eq(printed(dex:message(27))[3],28,"where NAME is written")
press(dex,"down",30)
press(dex,"z",120)
drawn(dex)
T.check(under(70),"and over those of a page")
T.eq(printed(dex:message(39))[3],40,"where OK is written")
T.eq(printed(dex:message(40))[3],216,"and CANCEL")

dex=open(player(true))
press(dex,"z",120)
press(dex,"z",120)
drawn(dex)
T.check(last("setBlendMode",function(call) return call[2]=="add" end),"places on the map shine")
press(dex,"right",120)
drawn(dex)
local ink=dex:kit():palette(18)[15*16+1]
T.check(last("setColor",function(call) return call[2]==ink end),"sizes are compared as shadows")

local left
local face=setmetatable({width=function() return 11 end},{__index=Font.new(cart)})
local put=love.graphics.draw
love.graphics.draw=function(what,...)
  local a={...}
  for i=1,#a do if type(a[i])=="number" then left=left or a[i] end end
  return put(what,...)
end
Font.draw(face,"A",128,0,{align="center"})
love.graphics.draw=put
T.eq(left,122,"text in the middle starts on a whole pixel")
T.finish()
