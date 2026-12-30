-- Real Twins and Bugsy battles, using the command choices from the Hive
-- route. Only the local event buses are installed. No mod is loaded.
local T=require("tests.harness").suite("HeartGold battle callbacks")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local Runtime=require("src.mods.Runtime")
local Phone=require("src.core.game4.field.Phone")
local Aim=require("tests.gen4.support.battle_aim")
local oldEvents,oldHooks,oldErrors,now=Runtime.events,Runtime.hooks,Runtime.errors,Phone.now
local bus=require("src.mods.Loader").new({fs={},generation=4,version="heartgold"})
Runtime.install(bus.events,bus.hooks,bus.errors)
Phone.now=function() return 1798391970 end

-- What the opponents do is settled, so that every event has its turn: a move
-- and the place it is for, turn by turn.
local Battle=require("src.core.game4.battle.Battle")
local plans={[167]={{40,1},{40,2},{40,1},{40,1}},[165]={{33,1},{4,2},{4,1},{4,1}},[123]={{98,1},{98,1}}}
function Battle:_decide(mon)
  local plan=(plans[mon.species] or {})[self.turns]
  local move=mon.moves[1]
  for _,m in ipairs(mon.moves) do if plan and m.id==plan[1] then move=m end end
  return {user=mon,move=move,target=self.double and self.allies[plan and plan[2] or 1] or self.ally}
end

local trace,choices={},{}
-- Position/party index. The reserve inherits Pidgey's position, but neither
-- its party index nor its queued Tackle. Reserves come in between turns.
local twins={"start",
  "open1","0/1 TACKLE 1/1","3/2 TACKLE 0/1","1/1 POISON_STING 0/1","2/2 TACKLE 1/1","close1",
  "open2","3/2 COMET_PUNCH 2/2","1/1 POISON_STING 2/2","2/2 PIDGEY fainted","close2","2/2 to 2/4 ONIX",
  "open3","0/1 FLAME_WHEEL 1/1","1/1 SPINARAK fainted","3/2 COMET_PUNCH 0/1","2/4 TACKLE 3/2","close3",
  "open4","0/1 FLAME_WHEEL 3/2","3/2 LEDYBA fainted","close4","win","won"}
local bugsy={"start",
  "open1","1/1 QUICK_ATTACK 0/1","0/1 FLAME_WHEEL 1/1","close1",
  "open2","1/1 QUICK_ATTACK 0/1","0/1 FLAME_WHEEL 1/1","1/1 SCYTHER fainted","close2","1/1 to 1/2 METAPOD",
  "open3","0/1 EMBER 1/2","1/2 METAPOD fainted","close3","1/2 to 1/3 KAKUNA",
  "open4","0/1 EMBER 1/3","1/3 KAKUNA fainted","close4","win","won"}
local function record(tag,b)
  T.eq(b.game.battle,b,"still inside the current battle at "..tag)
  trace[#trace+1]=tag
end
bus.events:on("battle.started",function(e)
  local b=e.battle
  record("start",b)
  T.same({e.kind,e.trainerId,e.trainerClass,e.double,e.species,e.speciesId,e.level},
    b.double and {"trainer",10,8,true,"SPINARAK",167,10} or {"trainer",21,67,false,"SCYTHER",123,17},
    "opening opponent")
end)
bus.events:on("battle.turn_started",function(e)
  local b=e.battle
  record("open"..e.turn,b)
  T.eq(e.turn,b.turns,"turn follows native commitment")
  choices[e.turn]=e
  if b.double then
    T.eq(e.actions[0],e.playerAction,"left ally command")
    for pos,a in pairs(e.actions) do T.eq(a.battler,pos,"command belongs to its battlefield position") end
  else T.eq(e.actions,nil,"no double command array in singles") end
end)
-- Use the public API 3 projection for effects. It must keep both indices.
local effects=require("src.mods.UnifiedCallbacks").new(bus,"battle_test").events
local function slot(row) return row.id.."/"..row.partyIndex end
local moveIds={TACKLE=33,POISON_STING=40,FLAME_WHEEL=172,COMET_PUNCH=4,QUICK_ATTACK=98,EMBER=52}
effects:on("battle.move_used",function(e)
  local a,t=e.user,e.target
  record(slot(a).." "..e.move.id.." "..slot(t),e.battle)
  T.same({e.turn,e.moveNum,e.moveId,e.userId,e.targetId,e.side,e.isCalled},
    {e.battle.turns,moveIds[e.move.id],e.move.id,a.id,t.id,a.side,false},"resolved move and target")
  T.check(a.hp>0 and t.hp>0,"move precedes damage")
end)
local function changed(e)
  local a=e.battler
  T.same({e.turn,e.battlerId,e.partyIndex,e.species,e.sideName,e.side.index},
    {e.battle.turns,a.id,a.partyIndex,a.species,a.side,a.id%2+1},"affected position and side")
  T.eq(slot(e.side.battlers[math.floor(a.id/2)+1]),slot(a),"side contains this battler")
  return a
end
effects:on("battle.fainted",function(e)
  local a=changed(e)
  T.eq(a.hp,0,"fainted after damage")
  record(slot(a).." "..a.species.." fainted",e.battle)
end)
effects:on("battle.battler_switched",function(e)
  local a=changed(e)
  T.check(e.previous.hp==0 and a.hp>0 and e.reason=="faint","only actual replacements")
  record(slot(e.previous).." to "..slot(a).." "..a.species,e.battle)
end)
bus.events:on("battle.turn_ended",function(e)
  record("close"..e.turn,e.battle)
  T.eq(e.turn,e.battle.turns,"closing the current turn")
  if e.battle.double and e.turn==2 then
    T.eq(e.battle.activeSlots[2],2,"the reserve only comes in after turn two")
  end
end)
bus.events:on("battle.ended",function(e)
  local b=e.battle
  record(e.result,b)
  T.eq(b.phase,"done","end on result dismissal")
  T.eq(b.player.party[b.active].hp,b.ally.hp,"final HP already stored")
end)

-- Pokérus after the first fight must not take the numbers of the second.
require("src.core.game4.field.Pokerus").roll=function(n) return n-1 end

local function quiet() return false end
local function play(loader)
  math.randomseed(123)
  require("src.core.game4.Rng").seed(123)
  local p=route33(0,155)
  p.party={{species=156,level=20,isStarter=true,nature=12,moves={33,98,172,52},experience=6057},
    {species=16,level=2,ivs={15,21,18,25,14,5}},p.party[2],
    {species=95,level=3,moves={300,33,106,20},ivs={25,20,25,15,15,15},item=156,ability=5}}
  p.inventory["26"],p.inventory["17"]=7,nil
  p.friendshipSteps=127 -- the walk between fights makes the friendship rolls
  local r=Run.new(cart,p)
  local g=r.game
  g.challenge=nil -- restore Game4:challenge in place of field_run's instant win
  g.audio.update,g.audio.fanfare,g.audio.fanfarePlaying,g.audio.effectPlaying=quiet,quiet,quiet,quiet
  g.mods=loader
  if loader then loader.game=g end
  math.randomseed(123)
  require("src.core.game4.Rng").seed(123)
  local frame=0
  local function tap(keys)
    for k in keys:gmatch("%S+") do
      frame=frame+1
      assert(frame<15000,"battle did not finish")
      g:keypressed(k)
      g:keyreleased(k)
      g:update(1/60)
    end
  end
  for _,id in ipairs({10,21}) do
    if id==21 then T.check(r:press("left"),"one step between encounters") end
    trace,choices={},{}
    g:challenge("trainer",id,function(result) trace[#trace+1]=result end)
    local b=g.battle
    while b.phase~="choose" do tap("z") end
    if b.menu=="field" then tap("z") end
    tap("z")
    if b.double then
      tap("z x")
      T.eq(b.menu,"moves","cancel target selection")
    end
    tap("x")
    T.eq(b.menu,"command","cancel Fight")
    if b.double then
      tap("z z z")
      T.eq(b.commandSlot,2,"first move is provisional")
      tap("x")
      T.eq(#b.pendingCommands,0,"back out of partner command")
      tap("z left z z z z z")
      T.check(b.panel and b.panel.notice and p.inventory["26"]==7,"medicine refused at full HP")
      tap("x x x x x up")
    end
    T.eq(b.turns,0,"no turn spent on cancellation")
    T.same(trace,loader and {"start"} or {},"no speculative turn events")
    while g.battle do
      if b.phase~="choose" then tap("z")
      elseif b.options then tap("x") -- decline switching between opponents
      elseif b.panel then Aim.party(b) tap("z") -- forced replacement
      elseif b.double and b.turns==1 and b.menu=="command" and b.commandSlot==1 then
        tap("left z z z z z") -- Super Potion after real damage
      elseif b.menu=="target" then Aim.target(b) tap("z")
      elseif b.menu=="moves" then
        -- Tackle for the opening pair and reserve, Flame Wheel then Ember for Bugsy.
        local want=b.ally.species==95 and 2 or b.ally.species~=156 and 1
          or b.double and b.turns<2 and 1 or not b.double and b.enemyIndex>1 and 4 or 3
        if b.cursor==want then tap("z")
        elseif (b.cursor>2)~=(want>2) then tap(want>2 and "down" or "up")
        else tap(want%2==0 and "right" or "left") end
      else tap("z") end
    end
    T.eq(b.turns,4,"four committed rounds")
    T.same(trace,loader and (b.double and twins or bugsy) or {"won"},
      "exact turn, move, faint, replacement and exit order for trainer "..id)
    if loader and choices[1] and choices[2] and choices[3] and choices[4] then
      local a,f=choices[1].playerAction,choices[1].enemyAction
      T.same({a.kind,a.id,a.moveNum,a.slot,a.target,f.id,f.target},
        b.double and {"move","TACKLE",33,1,1,"POISON_STING",0} or {"move","FLAME_WHEEL",172,3,1,"QUICK_ATTACK",0},
        "selected moves and targets")
      if b.double then
        local item=choices[2].actions[0]
        T.same({item.kind,item.itemId,item.item,item.index},{"item",26,"SUPER_POTION",1},"one committed item")
        T.eq(choices[2].actions[2].partyIndex,2,"original partner before fainting")
        T.eq(choices[3].actions[2].partyIndex,4,"same position now holds the reserve")
        T.eq(choices[3].actions[2].target,1,"original choice stays 1 when Onix actually hits 3")
        T.eq(choices[4].actions[1],nil,"fainted opponent has no command")
        T.eq(choices[4].actions[0].target,3,"the other opponent keeps its position")
      end
    end
  end
  T.same({p.party[1].hp,p.party[2].hp,p.party[4].hp,p.inventory["26"]},{22,0,19,6},"battle outcomes")
  return r:save(),{math.random(),math.random(),math.random()}
end
local plain,rolls=play(nil)
local observed,after=play(bus)
T.eq(#bus.errors,0,"no errors inside callbacks")
T.check(plain==observed,"unchanged encoded save, including party, PP and items")
T.same(after,rolls,"unchanged RNG")
Phone.now=now
Runtime.install(oldEvents,oldHooks,oldErrors)
T.finish()
