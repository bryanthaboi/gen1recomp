-- Real members 296/298 (Unity Tower) and 558/588/590 (Entralink).
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black and White tower and Entralink")
local Tower=require("src.core.game5.script.UnityTower")
local Link=require("src.core.game5.script.Entralink")
local Records=require("src.core.game5.script.Records")
local Script=require("src.core.game5.script.Script")
local City=require("src.core.game5.field.BlackCity")
local Services=require("src.core.game5.Services")

local function play(g,entry,actor,choices)
  local zone=g.field:zone(g.player.map)
  if type(actor)=="number" then actor=zone.actors[actor] end
  if actor then g.player.x,g.player.y,g.player.dir=actor.x,actor.y+1,"up" end
  if entry=="travel" then
    g.mode="menu"
    g.menu.recomp=require("src.core.game5.Recomp").new(g)
    local menu=g.menu.recomp
    for _,key in ipairs({"select","z","down","down","down","z"}) do menu:action(key) end
  elseif entry=="tree" then g:interact()
  else
    g:event(function()
      if entry==0 then assert(Script.enter(g,zone,true))
      else assert(Script.run(g,zone,entry,actor)) end
    end)
  end
  local pages={}
  for _=1,3000 do
    assert(not g.scriptError,g.scriptError)
    if not g.script then return table.concat(pages," ") end
    if g.mode=="dialogue" then
      pages[#pages+1]=table.concat(g.page," ")
      g:press("a")
    elseif g.mode=="confirm" or g.mode=="services" then
      if (g.mode=="confirm" or g.service and g.service.box and g.service.box.prompt) and g:printing() then
        g:press("a")
      end
      local index=g.mode=="services" and g.service.index or g.cursor
      local choice=choices and table.remove(choices,1) or 1
      for _=1,math.abs(index-choice) do g:press(index<choice and "down" or "up") end
      g:press("a")
    else g:step(1/60) end
  end
  error("stalled in "..g.mode.." in zone "..zone.id.." entry "..entry)
end

local function test(version,path)
  require("src.core.GameVersion").set(version)
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"),version)
  file:close()
  local g=require("src.core.Game5").new(version)
  g:init(cart,{})
  local p=g.player
  p.name,p.stage,p.starter,p.trainerId="Tester",6,495,77
  p.party={g.battle.data:mon(134,100)}
  g:place({map="zone:148",x=13,y=7,dir="up"})
  local peer={name="Iris",gender="girl",trainerId=12453,geonet={country=12,region=2},
    services={city=City.new(cart,938,1),personality=4,survey={hobby=5}}}
  p.geonet={country=9,region=1}
  Tower.meet(p,peer)
  T.check(play(g,3,2):find("0%."),"a local card alone cannot create a trade")
  T.check(play(g,4,3):find("This & That",1,true),"default hobby")
  Records.traded(p,peer.name,495,501)
  Tower.meet(p,peer)
  Tower.meet(p,peer)
  T.check(play(g,3,2):find("1%."),"one visitor after repeated meetings")
  play(g,1,0,{1,2})
  T.eq(p.map,"zone:149","elevator reaches the selected floor")
  T.check(play(g,2,0):find("Australia"),"correct floor name")
  T.check(play(g,3,1):find("Iris"),"guest introduction")
  T.check(p.services.tower.floors[1][1].met,"first meeting saved")
  T.check(play(g,3,1):find("Iris"),"return conversation")
  local second={name="Lynn",gender="girl",trainerId=123,geonet={country=1,region=0}}
  Records.traded(p,second.name,495,501)
  Tower.meet(p,second)
  play(g,10,6,{2,1})
  T.eq(p.services.tower.selected,1,"current floor keeps the same guests")
  play(g,10,6,{2,2})
  T.eq(p.services.tower.selected,2,"another country on the same map")
  T.check(play(g,3,1):find("Lynn"),"guest without a region")
  play(g,10,6)
  T.eq(p.map,"zone:148","elevator returns to lobby")
  T.check(Services.valid(p,g.battle,g.field),"guest book saveable")
  p.services.tower.selected=3
  T.check(not Services.valid(p,g.battle,g.field),"reject invalid selected floor")
  p.services.tower.selected=1
  p.cgear=true
  g:place({map="route",x=787,y=731,dir="up"})
  play(g,"travel")
  T.eq(p.map,"zone:279","C-Gear reaches the Entralink")
  T.check(Services.valid(p,g.battle,g.field),"valid return point")
  T.check(play(g,"tree"):find("bridge"),"home tree explains the bridge")
  play(g,"travel")
  T.check(p.map=="route" and p.x==787 and p.y==731 and not p.services.linkReturn,"return to Route 1")
  play(g,"travel")
  local city=p.services.city
  city.residents={}
  if city.forest then City.grow(cart,city) end
  local original=Script.snapshot(peer).services.city
  Link.meet(g,peer)
  play(g,1)
  play(g,"tree",nil,{1,1})
  T.eq(#city.residents,1,"tree invitation")
  for _,id in ipairs({294,295}) do
    g:place({map=g.field:mapName(id),x=9,y=54,dir="up"})
    local list=g.field:actors(p)
    local visitor=assert(list[#list].script==4 and list[#list])
    play(g,4,visitor,{2})
    T.eq(#g.field:actors(p),#list,"declined invitation keeps visitor")
    play(g,4,visitor)
    T.eq(#g.field:actors(p),#list-1,"accepted invitation removes visitor")
    T.eq(city.residents[#city.residents].from,peer.name,"visitor origin")
  end
  T.same(peer.services.city,original,"peer save remains untouched")
  T.check(Services.valid(p,g.battle,g.field),"updated residents are saveable")
end

T.check(not Records.valid({"Iris"},{{sent=0,received=501}}),"reject invalid trade species")
T.check(not Records.valid({[0]="Iris"}),"reject invalid partner index")
for _,version in ipairs({"black","white"}) do
  local path=os.getenv(version:upper().."_ROM")
  if path and path~="" then test(version,path) collectgarbage("collect") end
end
T.finish()
