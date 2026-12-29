-- The Pokéathlon Dome in the field: the course desk, shops, record machines and
-- the Friendship Room, through the real scripts. The region is opened in
-- memory only.
package.path="./?.lua;"..package.path
local Maps=require("src.core.game4.Maps")
local Screens=require("tests.gen4.support.screens")
local Records=require("src.core.game4.Records")
for id=280,287 do Maps[id]=Maps.all[id] end
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_dome_test: HEARTGOLD_ROM is not set");return end
local Run=require("tests.gen4.support.field_run")
local Data=require("src.core.game4.pokeathlon.Data")
local Save=require("src.core.game4.pokeathlon.Save")
local Script=require("src.core.game4.field.Script")
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end
local function player(rich)
  local p=Support.game(cart).player
  p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
  if rich then Support.fill(p) end
  return p
end
-- opts: menu(run,panel) plays a panel, picks gives the lines to choose.
local function visit(p,map,x,z,face,picks,menu)
  local said={}
  local at=0
  local run
  local loaded
  run=Run.new(cart,(function() p.map,p.x,p.z,p.dir=map,x,z,"down";return p end)(),{onMessage=function(_,bank,id) if loaded then said[#said+1]=bank.."/"..id end end})
  run.choose=function() at=at+1;return (picks or {})[at] end
  run.menu=menu or function(_,panel) panel:keypressed("x") end
  loaded=true
  if face then run:talk(face) end
  return run,said
end

-- Everything the scripts of the Dome use exists. Script 9852, courses with
-- friends, belongs to a part the port doesn't have.
for map,count in pairs{[280]=24,[281]=24,[282]=17,[284]=14,[285]=14,[286]=9,[287]=8} do
  for id=1,count do
    local missing=Script.missing(cart,map,id)
    eq(missing and missing[1],nil,"map "..map.." script "..id)
  end
end

-- The desk refuses a course while one of its events isn't built.
local p=player()
local opened=0
local closed=require("src.core.game4.pokeathlon.Events").get(0)
closed.built=false
local run,said=visit(p,281,23,10,"up",{1,1},function() opened=opened+1;error("no course should open") end)
eq(said[1],"312/0","desk greets");eq(opened,0,"nothing opens")
eq(Save.count(p,"joined"),0,"and nothing was joined")
closed.built=true
eq(p.party[1].species,155,"the party is as it was")

-- With events that are built the whole course runs from the desk.
local course=Data.course
Data.course=function() return {0,0,0} end
p=player()
local ticks=0
run,said=visit(p,281,23,10,"up",{1,1},function(self,panel)
  ticks=Support.play(panel,60000,Support.autoplay)
end)
Data.course=course
eq(ticks>5000,true,"the course was played")
eq(Save.count(p,"joined"),1,"joined once");eq(Save.points(p)>0,true,"points were won")
eq(Save.valid(p.pokeathlon),true,"what was saved is valid")
eq(run.game.menu,nil,"back in the field")
eq(#said>5,true,"the desk talks about the result")
local first=Save.count(p,"first")
eq(#Save.statues(p),first*3,"the winners get statues")
eq(p.map,281,"still in the Dome");eq(run:continue(),true,"save and continue after a course")

-- The shops, from the counter.
local function buy(self,shop)
  Screens.keys(shop,"z z z z x")
end
for _,at in ipairs{{36,"prizes"},{25,"cards"}} do
  p=player();Save.addPoints(p,50000)
  local kind
  visit(p,281,at[1],10,"up",{1,1},function(self,shop) kind=shop.kind;buy(self,shop) end)
  eq(kind,at[2],"counter "..at[1]);eq(Save.points(p)<50000,true,"points were paid at "..kind)
  eq(Save.valid(p.pokeathlon),true,"valid after "..kind)
end
-- By touch: the first good, yes, the thanks, then the way out.
do
  local Shop=require("src.core.game4.pokeathlon.Shop")
  local game=Support.game(cart);Save.addPoints(game.player,50000)
  local closed
  local shop=Shop.open(game,"cards",function() closed=true end)
  local function tap(x,y) Screens.tap(shop,x,y,400) end
  tap(30,50);eq(shop.page,"ask","asks first")
  tap(230,100);eq(shop.page,"list","no goes back");eq(Save.points(game.player),50000,"nothing paid")
  tap(30,50);tap(230,60);tap(5,5)
  eq(Save.card(game.player,0),true,"card bought by touch")
  eq(Records.get(game.player,36),50000-Save.points(game.player),"what was spent is counted")
  while shop.notice do tap(5,5) end
  tap(225,180);eq(closed,true,"left by touch")
end

-- The four machines, each from its own script.
for _,at in ipairs{{284,"CourseRecords"},{285,"Medals"},{286,"EventRecords"},{287,"Trophies"}} do
  local scenes={}
  for name in pairs(package.loaded) do
    if name:find("pokeathlon.screens.",1,true) then package.loaded[name]=nil end
  end
  p=player(true)
  run=visit(p,at[1],7,at[1]==287 and 12 or 5,nil,{1,1,1},function(self,panel)
    Support.play(panel,400,function(ui,n) if n%20==0 then ui:keypressed("x") end end)
    scenes[#scenes+1]=true
  end)
  for _,sign in ipairs(run.ev:mapData(at[1]).background) do
    if #scenes==0 then
      -- The medals and scrolls on show lie higher than the floor.
      p.x,p.z,p.y=sign.x,sign.z+1,run.w:height(at[1],sign.x,sign.z+1)
      if run.w:canStand(at[1],p.x,p.z) then run:talk("up") end
    end
  end
  eq(#scenes>0 and package.loaded["src.core.game4.pokeathlon.screens."..at[2]]~=nil,true,"machine of map "..at[1])
end

-- The Friendship Room shows the three winners, also after Continue.
p=player(true)
Save.setStatues(p,{{species=155},{species=25},{species=241}})
run=visit(p,287,7,12)
local function statues(r)
  local n=0
  for _,o in ipairs(r.w:allObjects(287)) do if o.id>=0xF6 and o.id<=0xF8 then n=n+1 end end
  return n
end
eq(statues(run),3,"three statues")
require("src.core.game4.pokeathlon.Statues").set(run.game)
eq(statues(run),3,"never more than three")
eq(run:continue(),true,"save and continue among the statues");eq(statues(run),3,"they still stand there")
print(("pokeathlon_dome_test: %d checks passed"):format(checks))
