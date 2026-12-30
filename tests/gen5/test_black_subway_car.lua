-- The ride inside the Battle Subway's cars, zone 75 and member 150 of a/0/5/7.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Subway car skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
require("tests.gen5._black_entry")
local T=require("tests.harness")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Scenes=require("src.core.game5.Scenes")
local Lifecycle=require("src.core.game5.Lifecycle")
local Services=require("src.core.game5.menu.Services")
local Profile=require("src.core.game5.Profile")
local Subway=require("src.core.game5.activities.Subway")
local text=require("src.core.game5.Text").new(cart)
local battle={data=require("src.core.game5.battle.Data").new(cart)}
function battle:label(mon) return tostring(mon.id) end
function battle:valid(mon) return self.data:valid(mon) end

local function actor(g,id)
  for _,a in ipairs(g.field.animation and g.field.animation.list or {}) do if a.id==id then return a end end
end

local function ride(platform,results,answers,gender,wins)
  local p=Profile.new()
  p.name,p.gender,p.stage,p.starter,p.flags="Metro",gender,5,498,{[0x960]=true}
  p.services={visited={},claimed={},care={},objects={}}
  p.party={}
  for i,id in ipairs({498,501,495,504}) do p.party[i]=battle.data:mon(id,60) end
  p.map,p.x,p.y,p.dir="zone:"..platform,12,16,"up"
  local log={places={},saves={},lines={},menus={},fights={},rows={}}
  local g={player=p,cart=cart,text=text,time=0,battle=battle,
    field=require("src.core.game5.Field").new(cart)}
  g.audio={effect=function() end,fanfare=function(_,id) log.fanfare=id end,fanfarePlaying=function() return false end}
  function g:place(at)
    p.map,p.x,p.y,p.dir=at.map,at.x,at.y,at.dir
    log.places[#log.places+1]=at.map
  end
  function g:say(s) log.lines[#log.lines+1]=p.map.." "..s end
  function g:ask() return true end
  local e
  function g:fight(_,options)
    e={}
    for _,id in ipairs({0xe0,0xe1,0xe2,0xe3}) do
      local a=actor(self,id)
      if a then e[id]={x=a.x,y=a.y,model=a.model} end
    end
    e.map,e.id,e.camera=p.map,options.facilityTrainer.id,p.x..","..p.y
    e.hidden=self.field.unseen==p.map
    log.fights[#log.fights+1]=e
    return table.remove(results,1)
  end
  Scenes.field=function(self,name)
    self.field:animate(self.player,name,0)
    assert(self.field:animate(self.player,name,60),"unfinished walk")
  end
  Scenes.timed=function(self,_,seconds) self.time=self.time+seconds end
  Services.choose=function(self,_,rows)
    if rows[1]==self.text:get(9,47,true) then return 1 end
    if p.map~="zone:75" then return #log.menus==0 and self.pick() or 1 end
    log.menus[#log.menus+1]=p.map
    log.rows[#log.rows+1]=table.concat(rows,",")
    local a=actor(self,0xe0)
    log.at=a.x..","..a.y
    return table.remove(answers,1)
  end
  local slot=0
  function g.pick() slot=slot%4+1 return slot end
  Lifecycle.write=function()
    log.saves[#log.saves+1]=p.map..":"..p.x..","..p.y
    return true
  end
  local state={points=0,best={[71]=21,[67]=21}}
  if wins then
    local team=Subway.team(battle.data,p,platform,{1,2,3})
    state.run={platform=platform,team=team,wins=wins,seed=77}
    state.best[platform]=math.max(state.best[platform] or 0,wins)
  end
  Subway.board(g,state,platform)
  T.eq(p.map..":"..p.x,"zone:"..platform..":"..p.x,"back on the platform")
  T.check(not g.car and not g.field.unseen and not (g.field.extras and g.field.extras["zone:75"]),"nobody is left in the car")
  return log,state,g
end

local function same(list,value)
  for _,v in ipairs(list) do if v~=value then return false end end
  return #list>0
end

local log,state=ride(67,{"win","win"},{1,2},"boy")
T.eq(#log.fights,2,"Continue leads to the next car")
T.check(same(log.saves,"zone:67:12,16"),"every save stands beside the attendant")
T.eq(table.concat(log.menus," "),"zone:75 zone:75","the menu appears inside the car")
T.eq(log.rows[1],"CONTINUE,REST,RETIRE","menu rows")
T.eq(log.at,"13,2","the player waits at the end of the car")
T.eq(log.fanfare,0x514,"the party is healed")
for i,fight in ipairs(log.fights) do
  T.eq(fight.map,"zone:75","battle "..i.." starts in the car")
  T.eq(fight.camera,"7,4","camera")
  T.check(fight.hidden,"only the walking figure is drawn")
  T.eq(fight[0xe0].x..","..fight[0xe0].y,"5,4","the player steps up")
  T.eq(fight[0xe2].x..","..fight[0xe2].y,"8,4","the opponent steps up")
  T.eq(fight[0xe0].model,1,"Hilbert's figure")
  T.check(not fight[0xe1] and not fight[0xe3],"nobody else is there")
end
T.eq(state.run.wins,2,"Rest keeps the streak")
T.check(table.concat(log.lines,"|"):find("zone:75 Current winning streak: 1!",1,true),"the streak is announced in the car")
local greeting=text:get(184,3*(log.fights[1].id-1)):match("^[^{]+")
local first=1
while log.lines[first]:sub(1,7)~="zone:75" do first=first+1 end
T.eq(log.lines[first]:sub(1,8+#greeting),"zone:75 "..greeting,"the opponent speaks first")

log,state=ride(67,{"lose"},{},"girl",20)
T.eq(log.fights[1].id,307,"Ingo waits in the last car")
T.eq(log.fights[1][0xe2].model,207,"Ingo's figure")
T.eq(log.fights[1][0xe0].model,4,"Hilda's figure")
T.check(not state.run and #log.menus==0,"a loss ends the ride without the menu")

log=ride(72,{"win","win"},{1,2},"girl")
for _,fight in ipairs(log.fights) do
  T.eq(fight[0xe0].x..","..fight[0xe0].y,"5,3","the player stands above")
  T.eq(fight[0xe1].x..","..fight[0xe1].y,"5,5","the partner stands below")
  T.eq(fight[0xe2].x..","..fight[0xe2].y,"8,5","first opponent")
  T.eq(fight[0xe3].x..","..fight[0xe3].y,"8,3","second opponent")
  T.eq(fight[0xe1].model,1,"Hilbert rides along")
end
T.eq(#log.fights,2,"both Multi cars")
T.finish("Black Subway cars")
