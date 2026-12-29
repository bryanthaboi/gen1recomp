-- The Wi-Fi Train of the Battle Subway, zone 73, with a server made up here.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Wi-Fi Train skipped (set BLACK_ROM)") return end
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
local Story=require("src.core.game5.Story")
local Desk=require("src.core.game5.activities.Desk")
local Link=require("src.core.game5.global.Link")
local Pad=require("src.core.game5.global.Pad")
local Records=require("src.core.game5.activities.MusicalRecords")
local Cast=require("tests.gen5._black_rooms")
local Server=require("tests.gen4.support.rooms")
local Standing=require("src.online.global.Standing")
local Train=require("src.core.game5.activities.WifiTrain")
local WifiDesk=require("src.core.game5.activities.WifiDesk")
local text=require("src.core.game5.Text").new(cart)
local battle=setmetatable({},{__index=require("src.core.game5.Battle").new(cart)})
function battle:label(mon) return tostring(mon.id) end
function battle:heal() end

Scenes.field=function(self,name)
  self.field:animate(self.player,name,0)
  assert(self.field:animate(self.player,name,60),"unfinished walk")
end
Scenes.timed=function(self,_,seconds) self.time=self.time+seconds end

local server=Server.new()
Link.transport=server.transport

local function new(zone)
  local p=Profile.new()
  p.name,p.gender,p.stage,p.starter,p.flags,p.vars="Metro","girl",5,498,{[0x960]=true,[0x2ab]=true},{}
  p.trainerId,p.party=11,{}
  for i,id in ipairs({498,501,495,504}) do p.party[i]=battle.data:mon(id,60) end
  p.party[1].nickname="Smoky"
  p.map,p.x,p.y,p.dir="zone:"..(zone or 73),12,16,"up"
  local g={player=p,cart=cart,text=text,time=0,battle=battle,field=require("src.core.game5.Field").new(cart),
    font={wrap=function(_,s) return {s} end},results={},numbers={},picks={},no={}}
  g.audio={effect=function() end,fanfare=function() end,fanfarePlaying=function() return false end}
  function g:clear() self.lines,self.menus,self.saves,self.foes={}, {}, {}, {} end
  g:clear()
  function g:place(at) p.map,p.x,p.y,p.dir,p.rail,p.upper=at.map,at.x,at.y,at.dir,nil,nil end
  function g:say(s) self.lines[#self.lines+1]=s end
  function g:ask(s)
    self.lines[#self.lines+1]=s
    for i,words in ipairs(self.no) do
      if s:find(words,1,true) then table.remove(self.no,i) return false end
    end
    return true
  end
  function g:music() end
  function g:fight(_,options)
    self.foes[#self.foes+1]=options.facilityTrainer
    if self.real then return self.real(options) end
    battle.turn=4
    local result=table.remove(self.results,1) or "win"
    if result=="lose" then for _,mon in ipairs(p.party) do mon.hp=0 end end
    return result
  end
  Services.open=function(_,screen,s)
    if screen==Pad then
      T.eq(s.total,2,"two digits")
      g.titles=(g.titles or "").."|"..s.title
      return table.remove(g.numbers,1)
    end
    g.lines[#g.lines+1]=s.line
    for _=1,1000 do
      local over,answer=s.job()
      if over then return answer or {} end
    end
    error("the server never answered")
  end
  local slot=0
  Services.choose=function(_,title,rows)
    g.menus[#g.menus+1]=table.concat(rows,",")
    if title:find("^Choose") then slot=slot%3+1 return slot end
    if p.map=="zone:75" then return table.remove(g.picks,1) or 1 end
    local wanted=table.remove(g.picks,1)
    for i,row in ipairs(rows) do if row==wanted then return i end end
    return type(wanted)=="number" and wanted or nil
  end
  Lifecycle.write=function()
    if g.broken then return false end
    g.saves[#g.saves+1]=p.map
    T.check(Desk.valid(Records.state(p),battle),"the save on "..p.map.." loads")
    return true
  end
  return g,p,Records.state(p)
end

local function said(g,words) return table.concat(g.lines,"|"):gsub("\n"," "):find(words,1,true)~=nil end
local function visit(g,...)
  local p=g.player
  p.map,p.x,p.y,p.dir,g.picks="zone:73",12,16,"up",{...}
  g:clear()
  local r=Desk.interact(g,nil,73,{script=10333})
  T.eq(r,true,"the attendant answers")
end
local function talk(g,x,y,dir)
  local p=g.player
  local at={up={0,-1},right={1,0}}
  p.x,p.y,p.dir=x-at[dir][1],y-at[dir][2],dir
  g:clear()
  Story.talk(g,"actor",x,y)
  T.check(not g.scriptError,"the script ends: "..tostring(g.scriptError))
end

-- ------- before the game is won

local g,p,state=new()
p.flags[0x960]=nil
visit(g)
T.check(said(g,"isn't ready yet"),"the train isn't ready before the game is won")
p.flags[0x960]=true

-- ------- giving up, trouble

visit(g,"Cancel")
T.check(said(g,"current rank is 1."),"the first rank")
T.eq(g.menus[1],"Board,Successive records,Info,Cancel","no earlier train yet")
T.check(not state.run and #g.saves==0,"nothing began")
visit(g,"Info","Cancel")
T.check(said(g,"seven cars") and said(g,"ranking system"),"two pages about the train")
visit(g,"Board")
T.check(g.titles:find("Enter Train Number (01-05)",1,true),"the server's count: "..g.titles)
T.check(said(g,"Cancel your challenge?") and not state.run,"Back leaves")
g.numbers,g.no={nil},{}
for why,words in pairs({offline="Unable to connect",no_route="maintenance"}) do
  server.away=why=="offline"
  server.fail["rooms/count"]=why~="offline" and {why,404} or nil
  visit(g,"Board")
  T.check(said(g,words),why.." is explained")
  T.check(not state.run and p.map=="zone:73","and the player stays")
end
server.away,server.fail=false,{}

-- ------- a train of others

server.trainers={
  Cast.trainer("KAZ",{lines={{bank=1,number=2,words={499}},{bank=2,number=0,words={1423}},{bank=3,number=2,words={499}}}}),
  Cast.trainer("MAY",{gender=1,look=9}),
  Cast.trainer("BAD",{team={Cast.mon(150,{94}),Cast.mon(503,{57}),Cast.mon(497,{202})}}),
  Cast.trainer("TWO",{team={Cast.mon(503,{57}),Cast.mon(503,{57}),Cast.mon(497,{202})}}),
}
g.numbers={"09","02"}
visit(g,"Board")
T.check(said(g,"no such Train Number. Please enter a number up to 5"),"a number too high")
T.check(said(g,"Receiving data for Rank 1, Train Number 2"),"the download") 
T.eq(server.sent and server.sent.rank,1,"the results are for the rank that was played")
T.eq(server.sent.room,2,"and its train")
T.eq(server.sent.wins,7,"seven wins")
T.eq(server.sent.score,7000+950-7*30+1000/30-1000/30%1,"three turns a car and no damage")
T.eq(server.sent.look,11,"the look of the Trainer ID")
T.eq(server.sent.team[1].nickname,"Smoky","the team goes along")
T.check(server.sent.lines[1].bank==1 and server.sent.lines[2].bank==2 and server.sent.lines[3].bank==3,"three sentences")
T.eq(server.sent.line.bank..","..server.sent.line.number,"2,13","and the one of a leader")
T.eq(#g.foes,7,"seven cars")
T.eq(g.foes[7].name..g.foes[7].class..","..g.foes[6].name..g.foes[6].class,"KAZ24,MAY49","the best player last")
T.check(g.foes[5].id>0 and g.foes[1].id>0,"the Subway's own Trainers fill the train")
T.eq(g.foes[7].party[1].level..g.foes[7].party[1].nickname,"50ROCKY","level 50")
T.eq(g.foes[7].party[1].moves[1].pp,15,"full PP")
T.check(g.foes[7].won:find("victory") or g.foes[7].won:find("win"),"what a player says after a win: "..g.foes[7].won)
T.eq(state.points,10,"Battle Points")
T.check(state.wifi.rank==2 and not state.wifi.result and not state.run,"promoted, sent and over")
T.eq(p.map..p.vars[0x4133],"zone:763","the end of the line")
T.eq(state.best[73],nil,"no best streak for this train")
talk(g,76,14,"right")
T.eq(p.map,"zone:73","home again")
T.check(not state.stop and not said(g,"send these results"),"nothing is left to send")

-- ------- the same train again

g.numbers={"02"}
state.wifi.rank=1
visit(g,"Board")
T.check(said(g,"until the next update"),"not twice on a day")
state.wifi.marks.day=1
server.fail["rooms/enter"]={"already",409}
g.numbers={"02"}
visit(g,"Board")
T.check(said(g,"until the next update") and not state.run,"nor when only the server knows")
server.fail={}

local asked=#server.asked
g.results={"win","lose"}
visit(g,"Earlier train")
T.eq(#server.asked,asked,"the earlier train needs no connection")
T.eq(g.foes[1].id,Train.next(g,state,{wins=0}).id,"with the same Trainers")
T.check(p.map=="zone:73" and not said(g,"send these results") and not state.wifi.result,"a loss counts for nothing")
local own=state.wifi.room.trainers[1]
T.eq(Train.next(g,state,{wins=0}).party[1].id,g.foes[1].party[1].id,"and the same teams")
state.points=0
visit(g,"Earlier train")
T.eq(state.points,5,"fewer Battle Points")
T.check(not said(g,"promoted") and state.wifi.rank==1,"and no rank")
talk(g,76,14,"right")

-- ------- losing

state.wifi.rank,state.wifi.streak=3,3
g.numbers,g.results,g.no={"01"},{"win","lose"},{"send these"}
visit(g,"Board")
T.check(said(g,"demoted to Rank 2"),"the fourth loss in a row costs a rank")
T.check(state.wifi.rank==2 and not state.wifi.streak,"the count starts over")
local kept=state.wifi.result
T.check(kept and kept.rank==3 and kept.wins==1,"the result waits")
T.eq(kept.score,1000+950-60-60+33,"with three that fainted")
g.no={"send them now"}
visit(g,"Cancel")
T.check(said(g,"previous results were not sent") and state.wifi.result,"it can wait longer")
server.away=true
visit(g)
T.check(said(g,"Unable to connect") and state.wifi.result,"and for a connection")
server.away=false
visit(g)
T.check(said(g,"were sent out") and not state.wifi.result and server.sent.wins==1,"then it's sent")
state.wifi.result=kept
server.fail["rooms/send"]={"not_entered",409}
visit(g)
T.check(not state.wifi.result,"one that is never taken is dropped")
server.fail={}

g.numbers,g.results,g.picks,g.no={"01"},{},{},{}
state.wifi.rank,state.wifi.streak=2,nil
visit(g,"Board")
T.check(state.wifi.rank==3,"up again") talk(g,76,14,"right")
state.wifi.rank,state.wifi.marks=1,nil

-- ------- resting, saving and retiring

g.numbers,g.no={"01"},{"Are you ready"}
visit(g,"Board")
T.check(said(g,"save and interrupt") and state.run and #g.foes==0,"rest before the first car")
visit(g,2)
T.check(said(g,"good to see you back") and #g.foes==1 and state.run.wins==1,"rest after a car")
T.check(state.run.tally.turns==3 and said(g,"Thank you for playing!"),"with what it took so far")
g.no={"resume your challenge","send these"}
visit(g)
T.check(not state.run and state.wifi.result.wins==1 and state.wifi.streak==1,"retiring is a loss")
state.wifi.result=nil

g.broken,g.numbers=true,{"02"}
local before=state.wifi
visit(g,"Board")
T.check(state.wifi==before and not state.run and said(g,"Unable to connect"),"a save that fails changes nothing")
g.broken=nil

-- ------- the Performance Monitor

for i=1,3 do
  server.leaders[i]={name="Top"..i,gender=0,look=i,version="black",line=i==1 and {bank=1,number=0,words={499}} or nil}
end
g.numbers={"11","04","01"}
visit(g,"Successive records")
T.check(g.titles:find("Enter Rank (01-10)",1,true) and said(g,"no such Rank"),"ranks one to ten")
T.check(said(g,"I've downloaded the Rank 4 Train No. 1's"),"the monitor is ready")
T.eq(#state.wifi.leaders.list,3,"three leaders")
local function monitor(...)
  p.map,g.picks="zone:66",{...}
  g:clear()
  require("src.core.game5.script.Script").run(g,g.field:zone("zone:66"),7,{script=7,id=1})
  T.check(not g.scriptError,"the monitor's script ends: "..tostring(g.scriptError))
end
monitor(1,2)
T.eq(g.menus[1]," 1  Top1, 2  Top2, 3  Top3","the leaders in order")
T.check(said(g,"Ace Trainer Top1\fPlease!") and said(g,"Pokémon Ranger Top2") or said(g,"Ranger Top2"),"what they say")
state.wifi.leaders=nil
monitor()
T.check(#g.menus==0 and #g.lines>0,"without any the monitor says so")

-- ------- a real battle

visit(g,"Cancel")
g.real=function(options)
  g.real=nil
  local b=battle
  assert(b:begin(p,"trainer",options))
  for n=1,60000 do
    if b.result then break end
    if b.mode=="message" then b:press("start") else b.cursor=b.mode=="commands" and 1 or n%b.count+1 b:press("a") end
  end
  g.hurt=options.judge.damage
  return b.result
end
state.run={platform=73,team=require("src.core.game5.activities.Subway").team(battle.data,p,73,{1,2,3}),
  wins=6,seed=5,scored=true,tally={turns=0,fainted=0,damage=0}}
state.wifi.room.trainers=Train.fill(1,{})
g.no={"send these"}
local run=state.run
visit(g,1,1)
T.check(g.hurt>0 and run.tally.damage==g.hurt,"the damage taken counts: "..tostring(g.hurt))
T.check(run.tally.turns>0,"and the turns")
T.check(p.party[1].hp==p.party[1].maxHp,"the party itself is untouched")

-- ------- Battle Videos

local Recording=require("src.core.game5.battle.Recording")
local Remote=require("src.online.global.Videos")
local function ride(trainers)
  local taped
  g.real=function(options)
    g.real,taped=nil,options.tape
    local b=battle
    assert(b:begin(p,"trainer",options))
    for n=1,60000 do
      if b.result then break end
      if b.mode=="message" then b:press("start") else b.cursor=b.mode=="commands" and 1 or n%b.count+1 b:press("a") end
    end
    return b.result
  end
  state.run={platform=73,team=run.team,wins=6,seed=5,tally={turns=0,fainted=0,damage=0}}
  state.wifi.room.trainers=trainers
  state.stop,g.no=nil,{"send these"}
  visit(g,1,1)
  return assert(taped.done,"the battle was recorded")
end
local mine=ride(Train.fill(1,{}))
T.check(mine.platform==73 and mine.car==7 and mine.foe.id>0 and not mine.foe.name,"one of the Subway's own keeps its number")
T.check(Recording.valid(mine,battle) and Recording.check(battle.data,mine),"and the battle runs the same again")
local met={name="Kris",gender=1,look=9,team={Cast.mon(501,{33}),Cast.mon(498,{33}),Cast.mon(495,{33})},
  lines={{bank=1,number=0,words={499}},{bank=1,number=0,words={499}},{bank=1,number=0,words={499}}}}
for i,mon in ipairs(met.team) do met.team[i]=assert(Train.clean(battle.data,mon)) end
local film=ride(Train.fill(1,{met}))
T.check(film.foe.id==0 and film.foe.name=="Kris" and film.foe.look==9,"a player keeps the name and the look")
T.check(Recording.valid(film,battle) and Recording.check(battle.data,film),"and that battle runs again too")
local _,shown=Recording.options(battle.data,film)
T.check(shown.facilityTrainer.class==Train.class(9) and shown.facilityTrainer.won==Train.says(g,met,2),"with the same class and words")
T.eq(Train.says(g,{lines={{bank=1,number=0,words={}}}},1),Train.says(g,{},1),"a sentence without its word is replaced")
local remote=Remote.new(nil,5,{battle=battle})
T.check(remote.kind.sound(remote.game,film) and remote.kind.head(remote.game,{type=73,streak=7,gender="boy"}),"others may watch it")
local function altered(change)
  local out={}
  for k,v in pairs(film) do out[k]=v end
  out.foe={}
  for k,v in pairs(film.foe) do out.foe[k]=v end
  change(out)
  return Recording.valid(out,battle)
end
T.check(not altered(function(v) v.foe.look=16 end),"no unknown look in a video")
T.check(not altered(function(v) v.foe.name=nil end),"nor a player without a name")
T.check(not altered(function(v) v.foe.lines={{bank=9,number=0,words={}}} end),"nor unknown words")
T.check(not altered(function(v) v.platform=67 end),"nor players on the other trains")
T.check(not altered(function(v) v.second=v.foe end),"nor a second one")
T.check(require("src.core.game5.Recorder").line(g,film):find("Wi-Fi",1,true)~=nil,"the Vs. Recorder names the train")
state.run=nil

-- ------- what a save may hold

local function refused(change,what)
  local kept=state.wifi
  state.wifi={}
  for key,value in pairs(kept) do state.wifi[key]=value end
  change(state.wifi)
  T.check(not Desk.valid(state,battle),what)
  state.wifi=kept
end
state.stop,state.run=nil,nil
T.check(Desk.valid(state,battle),"a sound save")
refused(function(w) w.rank=11 end,"no rank eleven")
refused(function(w) w.room={rank=1,room=1,trainers={}} end,"no empty train")
refused(function(w) w.result={rank=1,room=1,wins=2,score=9000,team={}} end,"no impossible score")
refused(function(w) w.leaders={rank=1,room=1,list={{name="A",gender=0,look=16}}} end,"no unknown look")
state.run={platform=73,team=run.team,wins=1,seed=5}
T.check(not Desk.valid(state,battle),"a ride needs its count")
state.run=nil

-- ------- the Trainers that fill a train

for rank=1,10 do
  local seen={}
  for _,entry in ipairs(Train.fill(rank,{})) do
    T.check(not seen[entry.id] and entry.id<=300,"seven different Trainers at rank "..rank)
    seen[entry.id]=true
  end
end

-- ------- Pokémon from older and newer games

local new=Train.clean(battle.data,Cast.mon(550,{57},{form=1,ability=120,abilitySlot=1,otSecret=9,language=2}))
T.check(new and new.pid and new.otSecret==9 and new.ability==120,"a changed form may keep the first one's Ability")
local old=Cast.mon(550,{57},{form=1})
old.pid,old.ivs,old.evs,old.otId,old.iv=nil,nil,nil,nil,12
old=Train.clean(battle.data,old)
T.check(old and not old.pid and old.maxHp>0,"one without the newer fields can fight")
T.eq(Train.clean(battle.data,Cast.mon(550,{57},{form=1,ability=26})),nil,"a foreign Ability can't")
T.check(Standing.score(8,{turns=0,fainted=0,damage=0})==7983,"the best score")
T.finish("Black Wi-Fi Train")
