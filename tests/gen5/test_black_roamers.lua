-- Tornadus and Thundurus: where they travel, how a meeting ends and the
-- weather they bring. BLACK_ROM adds the Route 7 storm and a battle.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black roaming Pokémon")
local Roamers=require("src.core.game5.field.Roamers")
local Weather=require("src.core.game5.field.Weather")
local C=require("src.core.game5.script.Commands")

local routes={319,321,326,329,331,337,345,348,355,365,368,370,374,378,383,387}
local known={}
for i,id in ipairs(routes) do known[i-1]=id end
local function fresh()
  local p={map="zone:387",party={{id=495,level=30,hp=10}},flags={},vars={},seen={},season=1,
    clock={offset=0,last=0}}
  return {player=p,season=1,
    field={zone=function(_,map) return {id=tonumber(map:match("%d+")),weather=0} end},
    battle={mon=function(_,id,level) return {id=id,level=level,hp=20,moves={{id=1,pp=1}}} end,
      data={personal=function() return {genderRatio=0,abilities={128,0,0}} end,
        mon=function(_,id,level,_,_,pid) return {id=id,level=level,pid=pid,hp=20,moves={{id=1,pp=1}}} end},
      move=function() return {pp=35} end,valid=function() return true end}}
end
local function call(op,g,args)
  local at,out=0,{}
  local function word() at=at+1 return args[at] end
  C[op]({g=g,word=word,value=word,write=function(_,id,n) out[id]=n end})
  return out
end

math.randomseed(7)
do
  local g=fresh()
  T.eq(call(0x1bd,g,{1,0x8010})[0x8010],0,"nothing roams before the storm")
  local first=true
  for _=1,60 do
    g.player.services=nil
    call(0x1bc,g,{1})
    first=first and g.player.services.roamers[2].at~=5
  end
  T.eq(first,true,"the storm never starts on Route 7")
  T.eq(call(0x1bd,g,{1,0x8010})[0x8010],1,"Tornadus roams")
  T.eq(call(0x1bd,g,{0,0x8010})[0x8010],0,"Thundurus does not")
  T.eq(g.player.seen["641"],true,"Pokédex entry")
  local entry=g.player.services.roamers[2]
  local away,ok=0,true
  for _=1,2000 do
    local before=entry.at
    Roamers.moveAll(g)
    if entry.at==16 then away=away+1 else ok=ok and known[entry.at]~=nil end
    ok=ok and (entry.at~=before)
  end
  T.eq(ok,true,"every move reaches another route")
  T.eq(away>250 and away<450,true,"it leaves the map about once in six moves")
  entry.at=5
  g.player.map="zone:337"
  T.eq(Weather.current(g),7,"strong storm on its route")
  T.eq(Weather.battle(g),"rain","rain in battle")
  local met=0
  for _=1,1000 do if Roamers.encounter(g)==entry then met=met+1 end end
  T.eq(met>420 and met<580,true,"half of the encounters")
  g.player.repelSteps,g.player.party[1].level=5,41
  T.eq(Roamers.encounter(g),nil,"a Repel keeps it away from a stronger Pokémon")
  g.player.repelSteps=nil
  local mon=entry.mon
  mon.hp,mon.moves[1].pp=3,0
  Roamers.finished(g,mon,"run")
  T.eq(entry.mon.hp,3,"lost HP stay lost")
  T.eq(mon.moves[1].pp,35,"PP come back")
  T.eq(entry.at~=5,true,"it moves on after a battle")
  mon.hp=0
  Roamers.finished(g,mon,"win")
  T.eq(Roamers.state(g.player,1),2,"defeated")
  Roamers.revive(g)
  T.eq(Roamers.state(g.player,1),1,"back after the Hall of Fame")
  T.eq(Roamers.valid(g.player.services.roamers,g.battle),true,"saved state")
  entry=g.player.services.roamers[2]
  Roamers.finished(g,entry.mon,"caught")
  T.eq(Roamers.state(g.player,1),3,"caught")
  Roamers.revive(g)
  T.eq(Roamers.state(g.player,1),3,"a caught one stays caught")
  T.eq(Roamers.valid(g.player.services.roamers,g.battle),true,"saved state once caught")
  T.eq(Roamers.valid({{state=1,at=20},{state=0}},g.battle),false,"unknown route refused")
end

local path=os.getenv("BLACK_ROM")
local file=path and io.open(path,"rb")
if not file then T.finish() return end
local rom=file:read("*a") file:close()
local cart=require("src.import.gen5.Cart").open(rom)
local Script=require("src.core.game5.script.Script")
local Storm=require("src.core.game5.script.Storm")
local field=require("src.core.game5.Field").new(cart)
local text=require("src.core.game5.Text").new(cart)
local battle=require("src.core.game5.Battle").new(cart)

local p={name="Test",map="zone:337",x=130,y=245,dir="right",stage=6,flags={},vars={},badges={},
  inventory={},money=0,balls=0,potions=0,party={battle.data:mon(495,60)},season=1,trainerId=1,seen={},caught={},
  clock={offset=0,last=0},services={visited={},claimed={},care={},objects={}}}
local g=setmetatable({player=p,field=field,text=text,cart=cart,time=0,said={},battle=battle,season=1},
  {__index=require("src.core.Game5")})
g.audio=setmetatable({fanfarePlaying=function() return false end},{__index=function() return function() end end})
function g:say(line) self.said[#self.said+1]=line end

local storms,highest={},0
do
  local thread=coroutine.create(function() assert(Script.run(g,field:zone(p.map),7,nil)) end)
  g.script=thread
  for _=1,4000 do
    local ok,err=coroutine.resume(thread)
    assert(ok,err)
    if coroutine.status(thread)=="dead" then break end
    storms[Weather.current(g)]=true
    if g.mode=="walkscene" then
      for _=1,2000 do
        local done=field:animate(p,g.field.animation.name,1/60)
        for _,a in ipairs(field.animation and field.animation.list or {}) do
          if a.id==251 and not a.hidden then highest=math.max(highest,a.lift or 0) end
        end
        if done then break end
      end
    end
    g.time=g.time+1
  end
  T.eq(coroutine.status(thread),"dead","the Route 7 storm ends")
  T.eq(p.vars[0x40c0],3,"the storm is over")
  T.eq(storms[7],true,"a strong storm breaks out")
  T.eq(highest>100,true,"Tornadus flies in from above")
  T.eq(Roamers.state(p,1),1,"Tornadus leaves to roam")
  T.eq(g.weather,nil,"the weather goes back to the route's")
end
local landing=Storm.track(cart,3)
T.eq(landing[#landing].lift,0,"Landorus lands")
T.eq(landing[1].lift,44,"Landorus hovers first")

do
  local mon=p.services.roamers[2].mon
  mon.hp=mon.hp-1
  battle:begin(p,"wild",{mon=mon,flees=true,weather="rain"})
  T.eq(battle.foe,mon,"the roaming Pokémon itself fights")
  T.eq(battle.weather,"rain","the storm follows it into battle")
  p.party[1].moves={{id=150,pp=40}}
  local fled=false
  for _=1,2000 do
    if battle.result then break end
    if (battle.message or ""):find("fled") then fled=true end
    battle:update(0.2)
    battle:press("a")
  end
  T.eq(battle.result,"run","it runs away")
  T.eq(fled,true,"it flees on its own turn")
  T.eq(mon.hp,mon.maxHp-1,"and keeps its HP")
end
T.finish()
