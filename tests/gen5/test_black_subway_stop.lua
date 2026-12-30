-- The platform between two sets of seven Battle Subway cars, zone 76 and
-- member 152 of a/0/5/7, and what trainers say after a battle.
local version=...=="white" and "white" or "black"
local path=os.getenv(version:upper().."_ROM")
if not path or path=="" then print("SKIP "..version.." Subway stop (no ROM)") return end
love=require("tests.love_stub")
require("tests.gen5._black_entry")
local T=require("tests.harness")
require("src.core.GameVersion").set(version)
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"),version)
file:close()
local Scenes=require("src.core.game5.Scenes")
local Lifecycle=require("src.core.game5.Lifecycle")
local Services=require("src.core.game5.menu.Services")
local Profile=require("src.core.game5.Profile")
local Story=require("src.core.game5.Story")
local Desk=require("src.core.game5.activities.Desk")
local Records=require("src.core.game5.activities.MusicalRecords")
local Subway=require("src.core.game5.activities.Subway")
local Train=require("src.core.game5.field.SubwayTrain")
local text=require("src.core.game5.Text").new(cart)
local battle={data=require("src.core.game5.battle.Data").new(cart)}
function battle:label(mon) return tostring(mon.id) end
function battle:valid(mon) return self.data:valid(mon) end
function battle:heal() end

Scenes.field=function(self,name)
  self.field:animate(self.player,name,0)
  assert(self.field:animate(self.player,name,60),"unfinished walk")
end
Scenes.timed=function(self,_,seconds) self.time=self.time+seconds end

local function person(g,id)
  for _,a in ipairs(g.field:actors(g.player)) do if a.id==id then return a end end
end

local function journey(platform,wins,gender)
  local p=Profile.new(version)
  p.name,p.gender,p.stage,p.starter,p.flags,p.vars="Metro",gender or "boy",5,498,{[0x960]=true,[0x2ab]=true},{}
  p.party={}
  for i,id in ipairs({498,501,495,504}) do p.party[i]=battle.data:mon(id,60) end
  p.map,p.x,p.y,p.dir="zone:"..platform,12,16,"up"
  local log={lines={},saves={},fights=0,menus={}}
  local g={version=version,player=p,cart=cart,text=text,time=0,battle=battle,field=require("src.core.game5.Field").new(cart),log=log,
    font={wrap=function(_,s) return {s} end}}
  g.audio={effect=function() end,fanfare=function(_,id) log.fanfare=id end,fanfarePlaying=function() return false end}
  function g:place(at) p.map,p.x,p.y,p.dir,p.rail,p.upper=at.map,at.x,at.y,at.dir,nil,nil end
  function g:say(s) log.lines[#log.lines+1]=s end
  function g:ask(s) if s then log.lines[#log.lines+1]=s end return true end
  function g:music() end
  function g:fight() log.fights=log.fights+1 return table.remove(g.results,1) or "lose" end
  local slot=0
  Services.choose=function(_,title,rows)
    log.menus[#log.menus+1]=table.concat(rows,",")
    if title:find("^Choose") then slot=slot%4+1 return slot end
    return g.pick or 1
  end
  Lifecycle.write=function()
    log.saves[#log.saves+1]=p.map
    T.check(Desk.valid(Records.state(p),battle),"the save on "..p.map.." loads")
    return true
  end
  local state=Records.state(p)
  state.best={[67]=21,[69]=21,[71]=21}
  state.best[platform]=math.max(state.best[platform] or 0,wins)
  local team=assert(Subway.team(battle.data,p,platform,platform<69 and {1,2,3} or {1,2}))
  state.run={platform=platform,team=team,wins=wins,seed=77}
  if platform>70 then state.run.partner=assert(Subway.partner(g,team,1)) end
  g.results={"win"}
  Subway.board(g,state,platform)
  return g,p,state,log
end

local function said(log,line) return table.concat(log.lines,"|"):find(line,1,true)~=nil end
local function talk(g,x,y,dir)
  local p=g.player
  local at={up={0,-1},right={1,0}}
  p.x,p.y,p.dir=x-at[dir][1],y-at[dir][2],dir
  g.log.lines={}
  Story.talk(g,"actor",x,y)
  T.check(not g.scriptError,"the script ends: "..tostring(g.scriptError))
end

local g,p,state,log=journey(67,6)
T.eq(g.scriptError,nil,"the arrival plays to its end")
T.eq(p.map..":"..p.x..","..p.y,"zone:76:75,14","seven wins end on the stop")
T.eq(p.vars[0x4133],2,"the challenge can go on")
T.check(said(log,"received 3 BP"),"the Battle Points are handed over")
T.eq(state.points,3,"Battle Points")
T.eq(log.saves[#log.saves],"zone:76","the record is saved on the stop")
local restored=assert(Profile.restore(require("src.core.game5.script.Script").snapshot(p),g.field,battle))
T.eq(restored.version,version,"Continue keeps the edition")
T.eq(restored.services.activities.stop.wins,7,"Continue keeps the seven-win stop")
T.check(not Train.present(g.field,restored),"the train has left after Continue")
T.check(not Train.present(g.field,p),"the train has left")
T.check(person(g,1).x==76 and person(g,1).y==14,"the attendant waits")
T.check(not person(g,2),"nobody rides along on a Single Train")
local guests=0
for _,a in ipairs(g.field:actors(p)) do
  if a.passenger then
    guests=guests+1
    T.check(g.field:walkable(p,a.x,a.y),"passenger "..a.id.." stands on the platform")
    talk(g,a.x,a.y,"up")
    T.check(said(log,(text:get(81,a.passenger.line,true):match("^[^{\n]+"))),"passenger "..a.id.." speaks")
  end
end
T.eq(guests,8,"passengers after one set")

g.pick,g.results=1,{"win","lose"}
talk(g,76,14,"right")
T.check(table.concat(log.menus,"|"):find("Continue Challenge,Return to Nimbasa City,Stay Here",1,true),"the attendant's menu")
T.eq(log.fights,3,"Continue leads to the next car")
T.eq(p.map..":"..p.x,"zone:67:11","a loss ends at Gear Station")
T.check(not state.run and not state.stop and p.vars[0x4133]==0,"nothing is left open")

g,p,state,log=journey(67,13)
T.eq(p.map,"zone:76","the second stop")
g.pick=2
talk(g,76,14,"right")
T.eq(p.map..":"..p.x..","..p.y,"zone:67:11,15","Return to Nimbasa City")
T.check(state.run.wins==14 and not state.stop,"the streak is kept")
T.eq(p.vars[0x4130],0,"the platform has nothing left to do")

g,p,state,log=journey(67,20)
T.check(said(log,"right to challenge") or said(log,"Super Single"),"the Super Single Train opens")
T.check(said(log,"received 10 BP"),"the boss's Battle Points")
T.eq(p.vars[0x4133],3,"the end of the line")
T.check(Train.present(g.field,p),"the train waits")
talk(g,76,14,"right")
T.eq(p.map,"zone:67","home from the end of the line")
T.check(not state.run,"the line is finished")

g,p,state,log=journey(68,48)
T.check(said(log,"trophy") and not p.flags[0x2ab],"the trophy is sent home")
T.check(state.trophies[68] and state.run.wins==49,"the Super Train goes on")

-- Three ordinary stops precede the Super line in the passenger table.
g,p,state,log=journey(68,20)
local gift=g.field:objectAt(p,21,14)
T.check(gift and gift.passenger and gift.passenger[5]==51,"the gift passenger is present")
local Inventory=require("src.core.game5.Inventory")
local before=Inventory.count(p,51)
talk(g,21,14,"up")
T.eq(Inventory.count(p,51),before+1,"the passenger gives item 51")
talk(g,21,14,"up")
T.eq(Inventory.count(p,51),before+1,"the gift cannot be collected twice")

g,p,state,log=journey(71,6,"girl")
T.eq(p.vars[0x4020],1,"Hilbert steps off too")
T.eq(person(g,2).x..","..person(g,2).y,"74,14","the partner's place")
talk(g,74,14,"up")
T.check(#log.lines>0,"the partner speaks")
g.pick,g.results=1,{"lose"}
talk(g,76,14,"right")
T.check(said(log,(text:get(9,103,true):match("^[^{\n]+"))),"the partner asks what to focus on")
T.eq(log.fights,2,"the pair rides on")
T.eq(p.map,"zone:71","back at Gear Station")

local activities=Records.state(Profile.new(version))
activities.stop={platform=67,wins=8,points=3}
T.check(not Desk.valid(activities,battle),"a stop needs seven wins")
activities.stop={platform=74,wins=7,points=3}
T.check(not Desk.valid(activities,battle),"a stop needs a line")

local opponent=Subway.trainer({cart=cart,text=text},1,67)
T.eq(opponent.won,text:get(184,1),"the line of a winner")
T.eq(opponent.lost,text:get(184,2),"the line of a loser")
local function ending(own,foe)
  local q=Profile.new(version)
  q.name,q.stage,q.starter,q.party="Metro",5,498,{battle.data:mon(own[1],own[2])}
  local b=require("src.core.game5.Battle").new(cart)
  local trainer=Subway.trainer({cart=cart,text=text},307,67)
  trainer.party={battle.data:mon(foe[1],foe[2])}
  assert(b:begin(q,"trainer",{facilityTrainer=trainer}))
  local lines={}
  for _=1,4000 do
    if b.result then break end
    if b.message and b.message~=lines[#lines] then lines[#lines+1]=b.message end
    if b.mode=="message" then b:press("start") else b.cursor=1 b:press("a") end
  end
  return b.result,table.concat(lines,"|"):gsub("\n"," ")
end
local result,lines=ending({500,100},{504,2})
T.eq(result,"win","a won battle")
T.check(lines:find("Bravo!!|Your talent has brought you",1,true),"the boss speaks after losing")
result,lines=ending({504,2},{500,100})
T.eq(result,"lose","a lost battle")
T.check(lines:find("Ah. Your battle was not bad at all.|However",1,true),"the boss speaks after winning")
T.finish(version.." Subway stop")
