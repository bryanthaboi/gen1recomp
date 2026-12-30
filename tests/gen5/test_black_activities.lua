-- Player cartridge, memory-only saves. Exercise the real menus and battle
-- entry point. Script battle outcomes here, combat has its own turn tests.
local version=...=="white" and "white" or "black"
local path=os.getenv(version:upper().."_ROM")
if not path or path=="" then print("SKIP "..version.." activities (no ROM)") return end
love=require("tests.love_stub")
require("tests.gen5._images")
require("tests.gen5._black_entry")
local T=require("tests.harness")
require("src.core.GameVersion").set(version)
local file=assert(io.open(path,"rb"))
local Cart=require("src.import.gen5.Cart")
local cart=Cart.open(file:read("*a"),version)
file:close()
local p=require("src.core.game5.Profile").new(version)
local Services=require("src.core.game5.Services")
local Subway=require("src.core.game5.activities.Subway")
local Persistence=require("src.core.game5.Persistence")
local g={player=p,cart=cart,answer=true,outcome="win",musicLog={},said={},
  battle=require("src.core.game5.Battle").new(cart),
  text=require("src.core.game5.Text").new(cart),
  field=require("src.core.game5.Field").new(cart)}
g.walks=require("tests.gen5._black_scenes")(g)
function g:ask(text)
  assert(#text>0)
  if type(self.answer)=="table" then return table.remove(self.answer,1) end
  return self.answer
end
function g:say(text)
  assert(#text>0)
  self.line=text
  table.insert(self.said,text)
end
function g:music(track) self.track=track table.insert(self.musicLog,track) end
function g:fight(kind,options)
  local trainer=options.facilityTrainer
  local first=self.player.party[1]
  assert(first.level==50 and first.hp==first.maxHp and not first.status)
  assert(#trainer.party==#self.player.party and #trainer.name>0)
  assert(self.battle:begin(self.player,kind,options))
  assert(self.battle.facility and self.battle.format==trainer.format)
  first.hp,first.status,first.item,first.moves[1].pp=1,2,nil,0
  self.last=trainer
  if self.outcome=="error" then error("interrupted") end
  return self.outcome
end

p.name,p.stage,p.starter="Metro",5,498
for _,id in ipairs({499,495,506,501}) do table.insert(p.party,g.battle:mon(id,18)) end
local first=p.party[1]
first.hp,first.status,first.item,first.moves[1].pp=7,1,17,1
local function visit(zone,x,y,choices)
  p.map,p.x,p.y,p.dir="zone:"..zone,x,y+1,"up"
  Services.visit(g)
  assert(g.field:tile(p,x,y+1)=="floor","counter requires walkable approach")
  g.line=nil
  local co=coroutine.create(function() return Services.interact(g,g.field:tile(p,x,y),x,y) end)
  local function step(choice)
    local ok,handled=coroutine.resume(co,choice)
    while ok and g.service and g.service.screen and not g.service.prompt and coroutine.status(co)~="dead" do
      local s=g.service
      if s.outfit then
        local Outfit=require("src.core.game5.activities.Outfit")
        for _,id in ipairs({28,63}) do Outfit.equip(s.outfit,id) end
      end
      ok,handled=coroutine.resume(co)
    end
    return ok,handled
  end
  local ok,handled=step()
  if ok and g.service and g.service.rows and g.service.rows[1]==g.text:get(9,47,true) then ok,handled=step(1) end
  for _,choice in ipairs(choices) do
    assert(ok,handled)
    assert(g.service and (g.service.prompt and p.party[choice] or g.service.rows[choice]),g.line or "unexpected menu")
    ok,handled=step(choice)
  end
  assert(ok,handled)
  if coroutine.status(co)~="dead" then ok,handled=coroutine.resume(co) end
  assert(ok,handled)
  assert(handled and coroutine.status(co)=="dead","unhandled counter")
end
local function board(choices,zone) visit(zone or 67,12,15,choices) end
local function exchange()
  local offer=require("src.core.game5.script.Shops").offer(g,0xfe)
  assert(offer.items[1]==46 and offer.prices[46]==1)
  -- Use the BP shop's actual confirmation, quantity and refusal paths.
  local menu=require("src.core.game5.menu.Services")
  local co=coroutine.create(function() menu.trade(g,offer) end)
  g.font={wrap=function(_,text) return {text} end}
  local ok,err=coroutine.resume(co)
  assert(ok,err)
  local s=g.service
  menu.press(g,"a")
  for _=1,16 do
    menu.update(g,10)
    if s.stage=="list" then break end
    if s.stage=="tell" or s.stage=="amount" then menu.press(g,"a")
    elseif s.asked then menu.press(g,g.answer and "a" or "b") end
  end
  assert(s.stage=="list","the BP shop did not finish")
  ok,err=coroutine.resume(co)
  assert(ok and coroutine.status(co)=="dead",err)
end
local function reload()
  p=assert(Persistence.read(g))
  g.player=p
  return p.services.activities
end
local crowd=p.party
p.party={crowd[1],crowd[2]}
board({})
T.check(g.line:find("three\neligible",1,true),"two Pokémon are not enough")
p.party=crowd
board({1})
local state=p.services.activities
T.check(not state.run and not g.last,"cancel team selection")
board({1,1,3})
T.check(not state.run and g.line:find("different"),"duplicate species")
p.party[2].item=17
board({1,2,3})
T.check(not state.run and g.line:find("different"),"duplicate items")
p.party[2].item=nil
p.party[2].egg=true
board({1,2,3})
T.check(not state.run and not g.last,"egg refused")
p.party[2].egg=nil
g.cart=Cart.new(function() return nil end,version)
board({1,2,3})
T.check(not state.run and g.line:find("re%-import"),"older cache prompts for re-import")
g.cart=cart
board({1,2,3,2})
T.check(state.run and state.run.wins==1 and g.last.format==0,"single win and rest")
T.check(p.party[1]==first and first.hp==7 and first.status==1 and first.item==17
  and first.moves[1].pp==1 and first.level==18,"original entrant unchanged")
state=reload()
T.check(state.run.wins==1 and state.run.team[1].item==17 and p.party[1].hp==7,"reload rested run")
state.run.team[7]=state.run.team[1]
T.check(not Services.valid(p,g.battle),"reject extra slot")
state.run.team[7]=nil
local second=state.run.team[2]
state.run.team[2]=state.run.team[1]
T.check(not Services.valid(p,g.battle),"reject duplicate saved participant")
state.run.team[2]=second
g.answer=false
board({},69)
g.answer=true
T.check(p.map=="zone:69" and state.run.wins==1,"stay on another platform")
g.said={}
board({2},69)
T.check(p.map=="zone:67" and state.run.wins==2,"guided back to the challenge")
T.check(table.concat(g.said,"|"):find(g.text:get(9,42,true):match("^[^\n{]+"),1,true),"the attendant says so")
state.run.wins,state.best[67]=1,1
g.outcome="error"
local original=p.party
local ok,err=pcall(Subway.car,g,state,assert(Subway.next(g,state.run)))
T.check(not ok and err:find("interrupted") and p.party==original,"restore after exception")
g.outcome="win"
board({1,1,1,1,1})
T.check(state.run.wins==7 and state.points==3 and state.best[67]==7,"seven wins")
state=reload()
T.eq(state.points,3,"points survive reload")
-- Overlay 21 +0x534e4: six cars and the last car of each ordinary set.
for _,format in ipairs({{67,3,307},{69,4,309}}) do
  local rows={{1,50,51,70},{31,70,71,90},{51,110,309,309}}
  local spread={}
  for seed=1,12 do
    local met={}
    for wins=0,20 do
      local run={platform=format[1],wins=wins,seed=seed*7919+math.floor(wins/7)}
      local trainer=assert(Subway.next(g,run))
      local row,last=rows[math.floor(wins/7)+1],wins%7==6
      local low,high=row[last and 3 or 1],row[last and 4 or 2]
      if wins==20 then low,high=format[3],format[3] end
      if trainer.id<low or trainer.id>high then T.check(false,"car "..wins+1 .." drew "..trainer.id) end
      if #trainer.party~=format[2] then T.check(false,"team size") end
      if wins%7==0 then met={} end
      if met[trainer.id] then T.check(false,"a set repeats trainer "..trainer.id) end
      met[trainer.id]=true
      if wins<13 and wins>6 and trainer.id<51 then spread.early=true end
      if wins>13 and wins<20 and trainer.id>90 then spread.late=true end
    end
  end
  T.check(spread.early and spread.late,"platform "..format[1].." uses each whole opponent range")
end
do
  local run=state.run
  local first=assert(Subway.next(g,run))
  T.eq(assert(Subway.next(g,run)).id,first.id,"the same opponent waits after Rest")
  local seed=run.seed
  run.seed=nil
  T.check(Services.valid(p,g.battle),"a run saved without a seed still loads")
  T.check(Subway.next(g,run) and run.seed,"and gets one on resume")
  run.seed=0
  T.check(not Services.valid(p,g.battle),"a damaged seed is refused")
  run.seed=seed
end
g.answer={false,false}
board({})
T.check(state.run.wins==7,"decline retirement")
g.answer={false,true}
board({})
g.answer=true
state=reload()
T.check(not state.run and state.best[67]==7,"retire preserves best")
g.answer=false
exchange()
T.check(not p.inventory[46] and state.points==3,"cancel exchange")
g.answer=true
p.inventory[46]=999
exchange()
T.eq(state.points,3,"full bag")
p.inventory[46]=nil
exchange()
T.check(p.inventory[46]==1 and state.points==2,"buy Protein")
g.outcome="lose"
board({1,2,3,4},69)
T.check(not state.run and g.last.format==1 and p.party[1].hp==7,"double loss restores party")
state=reload()
T.check(not state.run and state.points==2,"loss clears saved run")
g.outcome="win"
for platform,boss in pairs({[67]=307,[69]=309}) do
  local slots=platform==67 and {1,2,3} or {1,2,3,4}
  state.run={platform=platform,wins=20,team=assert(Subway.team(g.battle.data,p,platform,slots))}
  local trainer=assert(Subway.next(g,state.run))
  T.eq(trainer.id,boss,"boss roster")
  local mon=trainer.party[1]
  T.check(mon.evs and mon.hp==mon.maxHp and g.battle:valid(mon),"trained boss entrant")
  local result,points=Subway.car(g,state,trainer)
  T.check(result=="set" and points==10 and not state.run and state.best[platform]==21,"finish train")
end
state.points=-1
T.check(not Services.valid(p,g.battle),"invalid points refused")
state.points=0
exchange()
T.check(state.points==0 and p.inventory[46]==1,"insufficient points")
g.track=1007
visit(77,14,11,{})
T.eq(g.line,g.text:get(286,2,true),"leave the counter")
-- Member 154:11 leaves these values after the introductory lesson.
-- Returning from a show enters the lobby through its real map script.
p.inventory[578],p.vars[0x40b3],p.vars[0x4089],p.flags[0x27f]=1,1,2,true
g.said={}
visit(77,14,11,{3,2,6,2})
local said=table.concat(g.said,"|")
local told=true
for _,id in ipairs({0,59,63,54,2}) do
  local first=g.text:get(286,id,true):match("^[^\n{]+")
  told=told and said:find(first,1,true)~=nil
end
T.check(told,"the counter explains and asks again")
visit(77,18,11,{1,2})
T.check(g.track==1007 and not next(state.shows) and g.line==g.text:get(286,2,true),"Snivy practice")
visit(77,18,11,{1,1})
T.check(g.track==1007 and not next(state.shows) and g.line==g.text:get(286,2,true),"practice")
T.check(p.x==18 and p.y==12 and p.dir=="up","back at the counter")
T.check(g.walks[#g.walks].player.y<12 or g.walks[#g.walks][16],"through the door")
visit(77,14,11,{1,1})
T.check(not next(state.shows),"cancel show selection")
visit(77,14,11,{1,1,5})
T.check(g.track==1007 and not next(state.shows),"decline show")
local whole=p.party
p.party={{id=495,egg=true}}
visit(77,14,11,{1})
T.check(table.concat(g.said,"|"):find(g.text:get(286,44,true):match("^[^\n{]+"),1,true),"no eligible Pokémon")
p.party=whole
local both=true
function g:playMusical(controller,stage)
  self.musical=stage
  local open=stage.timeline.openTick
  while stage.tick<=stage.timeline.endTick+10 do
    local done,reason=controller.update(self,1/60,{
      left=stage.tick==open+1,right=both and stage.tick==open+201})
    assert(done~=nil,reason)
    if done then
      self.musical=nil
      return true
    end
  end
  error("Musical failed to finish")
end
for show=1,4 do
  visit(77,14,11,{1,1,show})
  T.eq(state.shows[show],2,"two unique Appeals")
  T.check(g.track==1007 and g.musicLog[#g.musicLog-1]==1109+show,"restore music")
end
both=false
visit(77,14,11,{1,1,1})
T.eq(state.shows[1],2,"shorter repeat keeps best")
state.shows[1]=3
T.check(not Services.valid(p,g.battle),"invalid record")
state.shows[1]=2
board({})
T.check(Persistence.write(g) and reload().shows[4]==2,"save Musical record")
T.finish(version.." activities")
