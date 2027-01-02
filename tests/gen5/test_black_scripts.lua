local T=require("tests.harness").suite("Black field scripts")
local Story=require("src.core.game5.Story")
local Script=require("src.core.game5.script.Script")
local Opening=require("src.core.game5.script.Opening")
local Commands=require("src.core.game5.script.Commands")
local Scenes=require("src.core.game5.Scenes")
local function words(...)
  local out={}
  for i=1,select("#",...) do
    local n=select(i,...)
    out[i]=string.char(n%256,math.floor(n/256)%256)
  end
  return table.concat(out)
end
local function host()
  local g={time=0,player={stage=5,flags={},vars={},party={{id=495}},starter=495,
    map="route",name="A",x=788,y=678,dir="up",townMap=true,inventory={},badges={},potions=0,balls=5},events={},field={},audio={}}
  function g.field:clearAnimation() end
  function g.audio:effect() end
  function g.audio:stopEffect() end
  function g.audio:effectPlaying() return false end
  function g.audio:cry(id) self.lastCry=id end
  function g.audio:cryPlaying() return false end
  function g.audio:fadeMusic() end
  function g:music(id) self.song=id end
  function g.audio:fanfare() end
  function g.audio:fanfarePlaying() return false end
  function g:say(text)
    self.events[#self.events+1]=text
    self.mode="dialogue"
    coroutine.yield()
  end
  function g:printing() return false end
  g.font={width=function(_,text) return #text*6 end}
  function g:ask(text) self.mode="confirm" return coroutine.yield() end
  function g:resume(answer)
    local ok,err=coroutine.resume(self.script,answer)
    assert(ok,err)
    if coroutine.status(self.script)=="dead" then self.script=nil end
  end
  function g:event(fn,...)
    assert(not self.script)
    local args={...}
    self.script=coroutine.create(function() fn(self,unpack(args)) end)
    self:resume()
  end
  function g:place(target)
    local p=self.player
    p.map,p.x,p.y,p.dir=target.map,target.x,target.y,target.dir
    p.rail,p.upper=target.rail,target.upper
    p.liftHeight=target.liftHeight
  end
  function g:finish(answer)
    for _=1,1600 do
      if not self.script then return end
      if Scenes.active(self.mode) then
        self.time=self.time+1/60
        Scenes.update(self,1/60,true)
      elseif self.mode=="services" then self:resume(answer and 1)
      else self:resume(answer) end
    end
    error("event did not complete")
  end
  return g
end

local function fixture(body)
  local g=host()
  g.cart={member=function() return words(2,0,0xfd13)..body end}
  function g.field:mapName(id) return "zone:"..id end
  function g.field:zone() return {id=7,script=14,text=22} end
  function g:fight(kind,options)
    T.eq(kind,"trainer","trainer command")
    T.eq(options.trainerId,42,"battle argument")
    self.mode="battle"
    return coroutine.yield()
  end
  return g
end

-- Resume a yielded battle, rewind a failed script, and exercise the limits
-- independently of cartridge availability. No profiles are opened or saved.
local g=fixture(words(0x23,3,0x10,3,8,1,0x11,1,0x1f)..string.char(255)..words(4,0,
  0x24,3,4,24,0,0x85,42,0,0,0x8d,0x4000,0xc2,9,10,11,0,2,0x23,4,5))
local function start(g)
  g:event(function(self)
    local _,err=Script.run(self,self.field:zone(),1)
    self.scriptError=err
  end)
end
start(g)
T.eq(g.mode,"battle",g.scriptError or "stop at the battle")
T.check(g.player.flags[4] and not g.player.flags[3],"flag test, call and return in order")
T.eq(g.player.vars[0x4000],nil,"pending result never committed")
if g.script then g:resume("win") end
T.eq(g.player.vars[0x4000],1,"battle outcome")
T.eq(g.player.map,"route","wait for warp fade")
g:finish()
T.eq(g.player.map,"zone:9","warp destination")
T.eq(g.player.y,11,"warp coordinates")
do
  local game=fixture(words(0x3c,0x400,74,0,0,0,0x3f,3,20,2))
  function game:say(text) self.page={text} self.mode="dialogue" coroutine.yield() end
  game.text={get=function() return "Line" end}
  start(game)
  T.check(game.page and game.mode=="dialogue","message displayed")
  game:resume()
  T.check(game.mode=="wipe" and not game.page,"closed page absent during effect")
  game:finish()
end
for _,case in ipairs({
  {words(0x23,9,0xeeee),"#14 entry 1 +0xA cmd 0xEEEE"},
  {words(0x28,0x4001),"binary range"},
  {words(0x1e,-6,-1),"instruction limit"},
  {words(4,-6,-1),"call depth"},
  {words(0x1e,-9,-1),"invalid script destination"},
  {words(0x0a,0x8000),"stack underflow"},
  {words(0x134,2),"#14 entry 1 +0x6 cmd 0x0134"},
}) do
  local bad=fixture(case[1])
  start(bad)
  T.check(bad.scriptError and bad.scriptError:find(case[2],1,true),bad.scriptError or case[2])
  T.eq(bad.player.flags[9],nil,"failed event rolled back")
end

do
  for _,scope in ipairs({0,1}) do
    local game=fixture(words(0xda,4,1,scope,2))
    start(game)
    local p=game.player
    T.check(p.vars[0x4035]==790 and p.fieldSettings[4].scope==scope,"tower matrix option")
    p.vars[0x4035]=nil
    local Maps=require("src.core.game5.field.Maps")
    local value=scope==1 and 790 or nil
    T.check(Maps.switched(p,4)==(scope==1) and p.vars[0x4035]==nil,"read-only legacy probe")
    Opening.restore(p)
    T.eq(p.vars[0x4035],value,"restore only recorded Gym option")
    for _,v in ipairs({0,791}) do
      p.vars[0x4035]=v
      T.eq(Opening.restore(p).vars[0x4035],v,"preserve existing selector")
    end
  end
  for _,setting in ipairs({false,42,{4},{[4]=false},{[4]={value=true,scope=1}}}) do
    local p={stage=5,flags={},vars={},fieldSettings=setting}
    T.eq(Opening.restore(p).vars[0x4035],nil,"unproven selector stays absent")
  end
  local cleared=fixture(words(0xda,4,0,1,2))
  start(cleared)
  T.eq(cleared.player.vars[0x4035],0,"clear tower option")
  local failed=fixture(words(0xda,4,1,1,0xeeee))
  failed.player.fieldSettings={[5]={value=1,scope=0}}
  start(failed)
  T.check(failed.scriptError and failed.player.vars[0x4035]==nil and
    failed.player.fieldSettings[4]==nil and failed.player.fieldSettings[5].value==1,
    "failed setter restores variables and settings")
end

do
  local bad=fixture(words(0xeeee))
  local p=bad.player
  p.map,p.x,p.y,p.dir,p.rail="zone:249",11,2,"right",4
  p.flags[99],p.vars[0x401e]=true,9
  p.services={stones={map="zone:195",[0]={x=12,y=39}}}
  function bad.field:triggerAt() return {script=1} end
  T.check(Story.step(bad,{x=3,y=1,rail=2}),"rail step event")
  bad:finish()
  T.check(bad.scriptError and p.x==3 and p.y==1 and p.rail==2,"rail step rollback")
  function bad.field:zone() return {id=7,script=14,init=15,text=22} end
  bad:event(Story.warp,{map="zone:7",x=5,y=6,dir="up"})
  bad:finish()
  T.check(bad.scriptError and p.map=="zone:249" and p.x==3 and p.y==1 and p.rail==2,
    "rail exit rollback")
  T.check(p.flags[99] and p.vars[0x401e]==9,"failed entry restores map locals")
  T.eq(p.services.stones[0].x,12,"failed entry restores puzzle state")
  p.map,p.x,p.y,p.rail="zone:155",25,43,nil
  T.check(Story.step(bad,{x=25,y=44,upper=true}),"upper exit event")
  bad:finish()
  T.check(p.upper and p.x==25 and p.y==44,"upper exit rollback")
  bad:event(Story.warp,{map="zone:7",x=5,y=6,dir="up"})
  bad:finish()
  T.check(p.upper and p.map=="zone:155","upper warp rollback")
  p.map,p.x,p.y,p.upper="zone:200",4,60,nil
  p.season,bad.season,p.services.month=4,4,12
  local place=bad.place
  function bad:place(target)
    place(self,target)
    if target.map=="zone:198" then
      p.season,self.season,p.services.month,p.services.day=1,1,13,367
    end
  end
  bad:event(Story.warp,{map="zone:198",x=140,y=203,dir="down"})
  bad:finish()
  T.check(bad.scriptError and p.map=="zone:200" and p.season==4 and bad.season==4
    and p.services.month==12 and p.services.day==367,"failed exit retains winter and new day")
end

do
  local game=host()
  game:event(Scenes.timed,"stone",0.5)
  Scenes.update(game,0,true)
  T.check(Scenes.active(game.mode) and game.script,"stone cannot skip on input")
  game.time=0.5
  Scenes.update(game,1/60,false)
  T.check(not game.script,"stone clock releases input")
end

do
  local game=fixture(words(2))
  local player,mods=game.player,{}
  player.modData,player.returnPoint=mods,5
  player.party[1].hp,player.inventory[17]=51,3
  function game.field:tile() return "actor" end
  function game:fight()
    self.player.party[1].hp=0
    self.player.inventory[17]=nil
    return "lose"
  end
  game:event(Story.wild)
  T.check(game.mode=="dialogue" and player.party[1].hp==51 and player.inventory[17]==3
    and player.modData==mods and player.map=="route","blocked wild recovery restores encounter")
  game:finish()
  player.map,player.x,player.y="zone:41",7,12
  player.services={objects={[player.map]={[10]={x=7,y=12,dir="up"}}}}
  local zone={id=41,script=82,init=83}
  function game.cart:member() return words(9,0,0) end
  local ok,err=Script.enter(game,zone,true)
  T.check(not ok and err and player.services.objects[player.map][10].x==7,
    "failed recovery hook restores prior visit")
  zone.init=nil
  assert(Script.enter(game,zone,false))
  T.check(player.services.objects[player.map][10],"nonfresh visit retains pose")
  assert(Script.enter(game,zone,true))
  T.eq(player.services.objects[player.map][10],nil,"fresh recovery resets placement")
end
local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local text=require("src.core.game5.Text").new(cart)
  local function session()
    local game=host()
    game.cart,game.field=cart,field
    game.lines={}
    game.text={get=function(_,bank,id,story)
      game.lines[#game.lines+1]=bank.."."..id
      return text:get(bank,id,story)
    end}
    game.battle={name=function(_,id) return text:get(70,id,false) end,
      data=require("src.core.game5.battle.Data").new(cart)}
    function game.battle:heal(p) self.healed=true end
    Opening.sync(game.player)
    return game
  end
  -- Fresh Center entry sets the recovery point. Reloading does not
  -- replace it, and an interrupted entry must keep the previous one.
  for _,row in ipairs({{41,5,29},{122,10,121}}) do
    local game=session()
    local p=game.player
    local center=field:mapName(row[1])
    local zone=field:zone(center)
    p.map,p.x,p.y,p.dir=center,7,18,"up"
    p.returnPoint=1
    game:event(function() assert(Script.enter(game,zone,false)) end)
    game:finish()
    T.eq(p.returnPoint,1,"same map preserves return point")
    local bad={id=zone.id,init=999999}
    local ok=Script.enter(game,bad,true)
    T.check(not ok and p.returnPoint==1,"failed arrival restores return point")
    game:event(function() assert(Script.enter(game,zone,true)) end)
    game:finish()
    T.eq(p.returnPoint,row[2],"fresh Center entry registers the interior")
    if row[1]==41 then
      local target=require("src.core.game5.field.ReturnPoints").blackout(field,p)
      T.check(target and target.map==center and field:objectAt(p,7,12).id==10,
        "checking a fresh recovery leaves the current visitor in place")
      p.x,p.y,p.dir=7,13,"up"
      game:event(Story.talk,"actor",7,12)
      game:finish(true)
      T.check(p.flags[0x169] and not field:objectAt(p,7,12),"visitor leaves before the Gym")
    end
    p.map,p.x,p.y,p.dir=field:mapName(row[3]),27,9,"up"
    p.upper=true
    game:event(function()
      local event={g=game,result="lose"}
      Commands[0x8c](event)
      T.check(event.done,"loss ends the encounter")
    end)
    game:finish()
    T.check(p.map==center and p.x==7 and p.y==12 and p.dir=="down"
      and not p.upper and not p.rail and game.battle.healed,"recover at the registered Center")
  end
  local visited={}
  do
    local game=session()
    local p=game.player
    p.map,p.x,p.y="zone:195",16,39
    p.services={stones={map=p.map,[0]={x=12,y=39}}}
    p.flags[10],p.vars[0x4000]=true,1
    game:event(Story.blackout)
    game:finish()
    T.check(p.map=="home" and not p.services.stones and not p.flags[10]
      and not p.vars[0x4000],"blackout clears map state")
  end
  local original={}
  for op,fn in pairs(Commands) do
    original[op]=fn
    Commands[op]=function(s)
      visited[op]=true
      return fn(s)
    end
  end
  for _,answer in ipairs({true,false}) do
    local game=session()
    game.player.map="town"
    game:event(Story.talk,"local",774,749)
    T.eq(game.mode,"confirm",game.scriptError or "cartridge prompt")
    game:finish(answer)
    T.eq(table.concat(game.lines,","),answer and "428.25,428.26" or "428.25,428.27","branch by choice")
  end
  local declined=session()
  Story.step(declined)
  declined:finish(false)
  T.eq(declined.scriptError,nil,"declined event")
  T.eq(declined.player.vars[0x407c],1,"declining leaves objective open")
  T.eq(declined.player.y,679,"movement backs away")
  T.eq(table.concat(declined.lines,","),"349.16,349.17","decline dialogue")
  for _,sight in ipairs({true,false}) do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:319",754,sight and 637 or 634,"up"
    p.party[1].hp=8
    local count=0
    function game:fight(kind,options)
      count=count+1
      T.eq(options.trainerId,1,"trainer from object script")
      return "win"
    end
    if sight then T.check(Story.step(game),"trainer sight")
    else game:event(Story.talk,"actor",754,633) end
    game:finish()
    T.eq(game.scriptError,nil,"trainer encounter")
    T.check(p.defeatedTrainers and p.defeatedTrainers[1],"trainer flag sight="..tostring(sight).." battles="..count)
    T.check(not Story.step(game),"no automatic repeat")
    game:finish()
    game:event(Story.talk,"actor",754,633)
    game:finish()
    T.eq(game.scriptError,nil,"defeated trainer talk")
    T.eq(count,1,"battle once")
  end
  -- The second tower stair approach has sight type 11. Its four
  -- trainers use individual rosters, including when approached directly.
  for _,case in ipairs({{"left","win"},{"left","lose"},{"up","win"}}) do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:340",16,13,case[1]
    p.party[1].hp=30
    local count=0
    function game:fight(kind,options)
      count=count+1
      T.check(kind=="trainer" and options.trainerId==118 and not options.secondTrainerId,
        "tower single roster")
      return case[2]
    end
    if p.dir=="left" then T.check(Story.step(game),"tower sight")
    else
      p.y,p.dir=14,"down"
      game:event(Story.talk,"actor",16,15)
    end
    game:finish()
    T.eq(game.scriptError,nil,"tower trainer")
    if case[2]=="lose" then
      T.check(p.map=="home" and not (p.defeatedTrainers and p.defeatedTrainers[118]),
        "tower loss preserves opponent")
    else
      T.check(p.defeatedTrainers[118] and not Story.step(game),"tower win persists")
    end
    T.eq(count,1,"one tower battle")
    field:clearAnimation()
  end
  for _,case in ipairs({{"right","win"},{"right","lose"},{"up","win"}}) do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:348",362,175,case[1]
    p.party[1].hp=30
    local count=0
    function game:fight(kind,options)
      count=count+1
      T.check(kind=="trainer" and options.trainerId==181 and not options.secondTrainerId,
        "Route 9 single roster")
      return case[2]
    end
    if p.dir=="right" then T.check(Story.step(game,{x=361,y=175}),"Route 9 sight")
    else
      p.y=174
      game:event(Story.talk,"actor",362,173)
    end
    game:finish()
    T.eq(game.scriptError,nil,"Route 9 trainer")
    if case[2]=="lose" then
      T.check(p.map=="home" and not (p.defeatedTrainers and p.defeatedTrainers[181]),
        "Route 9 loss preserves opponent")
    else
      T.check(p.defeatedTrainers[181] and not Story.step(game),"Route 9 win persists")
    end
    T.eq(count,1,"one Route 9 battle")
    field:clearAnimation()
  end
  for _,x in ipairs({64,65}) do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:155",x,70,"up"
    p.party[1].hp=8
    local count=0
    function game:fight(kind,options)
      count=count+1
      T.eq(options.trainerId,32,"paired trainer roster")
      T.eq(options.secondTrainerId,nil,"shared roster loaded once")
      return "win"
    end
    T.check(not Story.step(game),"one healthy member outside paired sight")
    p.y=68
    game:event(Story.talk,"actor",x,67)
    game:finish()
    T.eq(game.scriptError,nil,"paired refusal")
    T.eq(game.lines[#game.lines],x==64 and "189.206" or "189.202","paired refusal text")
    T.eq(count,0,"no singles substitute")
    p.party[2]={id=504,hp=8}
    p.y=70
    T.check(Story.step(game),"paired sight")
    game:finish()
    T.eq(game.scriptError,nil,"paired trainer encounter")
    T.check(table.concat(game.lines,","):find("189.199,189.203",1,true),"both introductions")
    T.check(p.defeatedTrainers and p.defeatedTrainers[32],"paired trainer flag")
    T.check(not Story.step(game),"paired sight cleared")
    game:event(Story.talk,"actor",x,69)
    game:finish()
    T.eq(game.scriptError,nil,"paired rematch text")
    T.eq(game.lines[#game.lines],x==64 and "189.205" or "189.201","individual followup")
    T.eq(count,1,"paired battle once")
  end
  for _,sight in ipairs({true,false}) do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:155",42,sight and 71 or 41,sight and "up" or "right"
    p.party[1].hp=8
    local trainer,item=sight and 26 or 28,sight and 150 or 151
    function game:fight(kind,options)
      T.eq(options.trainerId,trainer,"ranger encounter")
      return "win"
    end
    if sight then T.check(Story.step(game),"ranger sight")
    else game:event(Story.talk,"actor",43,41) end
    game:finish()
    T.eq(game.scriptError,nil,"ranger battle")
    T.eq(p.inventory[item],1,"berry from trainer data")
    game:event(Story.talk,"actor",sight and 42 or 43,sight and 70 or 41)
    game:finish()
    T.eq(game.scriptError,nil,"ranger after battle")
    T.eq(p.inventory[item],1,"berry once")
  end
  -- The street hooks create transient managers. A reload must not
  -- replay the story assignments preceding the setup instruction.
  do
    local serializer=require("src.core.SaveSerializer")
    local game=session()
    game.player.map="zone:30"
    local function warp(zone,anchor)
      game:event(Story.warp,assert(field:warp(game.player,zone,anchor)))
      game:finish()
      T.eq(game.scriptError,nil,"street warp "..zone)
    end
    for _,pair in ipairs({{32,4,0},{33,2,3},{34,3,4}}) do
      local id=pair[1]
      warp(id,pair[2])
      local street=field.street
      T.eq(field.activeStreet,id,"street ID")
      T.eq(#street.slots,32,"transient slots")
      game:event(function(g)
        local ok,err=Script.enter(g,field:zone(g.player.map))
        T.check(ok and field.street==street,err or "idempotent setup")
      end)
      game:finish()
      local before=serializer.encode(game.player)
      game.player=assert(serializer.decode(before))
      T.check(Story.restoreStreet(game) and field.activeStreet==id,"restore street")
      T.eq(serializer.encode(game.player),before,"no street data in save")
      T.check(field.street~=street and next(street.slots)==nil,"old slots released")
      street=field.street
      if id==32 then
        T.eq(game.player.vars[0x40b2],0,"street entry assignment")
        Story.tickStreet(game,1/30)
        T.eq(street.ticks,1,"active street tick")
        local slot=street.slots[1]
        -- Prepare the two script boundaries on a decoded street actor.
        for _,script in ipairs({10350,10377}) do
          slot.x,slot.y,slot.dir=game.player.x,game.player.y-1,"down"
          slot.active,slot.special,slot.script=true,true,script
          game.player.dir="up"
          game:event(Story.talk,"floor",slot.x,slot.y)
          T.eq(slot.script,script,"still waiting for speech")
          game:finish()
          T.eq(game.scriptError,nil,"street dialogue")
          T.check(not slot.script and not slot.special and game.lines[#game.lines]:match("^159%."),
            "pedestrian resumes walking after dialogue")
        end
        local cart=game.cart
        game.cart={member=function(_,path,member)
          if member==67 then return words(4,2,0,3,1,0,0) end
          return cart:member(path,member)
        end}
        game:event(Story.warp,assert(field:warp(game.player,33,2)))
        game:finish()
        T.check(game.scriptError and game.scriptError:find("#66 entry 2 +0xFC cmd 0x0134",1,true),
          "unmatched setup rejected at command")
        T.check(game.player.map=="zone:32" and field.street==street and #street.slots==32,
          "failed transition retains manager")
        game.cart=cart
      end
      warp(30,pair[3])
      T.check(not field.street and not field.activeStreet and next(street.slots)==nil,
        "teardown on exit")
    end
    warp(32,4)
    local street=field.street
    game:event(Story.warp,assert(field:warp(game.player,30,0)))
    T.check(game.mode=="fade" and field.street==street,"pre-transition cancellation boundary")
    game.script=nil
    Story.clearStreet(game)
    T.check(not field.street and next(street.slots)==nil,"session reset")
  end
  -- Prepared trainer-car encounters, independent of the ride controls.
  for i,t in ipairs({{16,15,4,67},{49,40,0,69}}) do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:63",t[1],t[2],"up"
    local effects={}
    function game.audio:effect(id) effects[#effects+1]=id end
    function game:fight(kind,options)
      T.eq(options.trainerId,t[4],"trainer car opponent")
      return "win"
    end
    local function run(entry)
      game:event(function(g) assert(Script.run(g,field:zone(p.map),entry)) end)
    end
    run(7)
    Scenes.update(game,1/60,true)
    local pose=field:pose(p)
    T.check(pose.jumpStart==0 and pose.jumpEnd==16,"jump timing")
    for tick=1,16 do
      Scenes.update(game,1/30,false)
      if tick==8 then
        for _,actor in ipairs(pose.list) do
          if actor.id==t[3] then
            T.check(actor.y==t[2]-1 and actor.lift==12,"jump midpoint")
          end
        end
      end
    end
    game:finish()
    local landed=p.services.objects[p.map][t[3]]
    T.check(landed.x==t[1] and landed.y==t[2] and p.y==t[2]+2,"trainer lands on platform")
    T.check(effects[#effects-1]==0x55e and effects[#effects]==0x67b,"jump sound order")
    run(8)
    game:finish()
    T.check(p.flags[0x73+i] and p.services.coaster.trainers[i],"trainer cleared")
    field:clearAnimation()
  end
  for bits=0,3 do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:64",39,11,"up"
    p.flags[0x74],p.flags[0x75]=bits%2==1,bits>=2
    game:event(Story.warp,assert(field:tile(p,39,10)))
    game:finish()
    T.eq(game.scriptError,nil,"coaster trainer setup")
    local state=p.services.coaster
    T.same(state.trainers,{bits%2==1,bits>=2},"initial car availability")
    state.trainers[1],state.trainers[2]=true,true
    game:event(function(g) assert(Script.enter(g,field:zone(p.map))) end)
    game:finish()
    T.same(state.trainers,{true,true},"zero preserves previously completed cars")
  end
  do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:64",39,11,"up"
    p.flags[0],p.flags[99],p.flags[100]=true,true,true
    p.vars[0x4000],p.vars[0x401e],p.vars[0x401f]=1,2,3
    p.flags[0x74],p.flags[0x75]=true,true
    game:event(Story.warp,assert(field:tile(p,39,10)))
    game:finish()
    T.eq(game.scriptError,nil,"coaster entrance")
    T.check(not p.flags[0] and not p.flags[99] and p.flags[100],"local flag boundaries")
    T.check(not p.vars[0x4000] and not p.vars[0x401e] and p.vars[0x401f]==3,
      "local variable boundaries")
    T.check(p.flags[116] and p.flags[117] and p.services.coaster.trainers[1]
      and p.services.coaster.trainers[2],"trainer-car flags survive entry")
    p.vars[0x4001],p.flags[99]=1,true
    T.check(Script.arrive(game,field:zone(p.map)) and p.vars[0x4001]==1 and p.flags[99],
      "condition check keeps local state")
    p.services.objects["zone:114"]={[3]={x=19,y=54},[1]={x=18,y=61}}
    game:event(Story.warp,assert(field:warp(p,114,0)))
    game:finish()
    T.check(not game.scriptError and not p.vars[0x4001] and not p.services.objects[p.map][3]
      and p.services.objects[p.map][1],"fresh switches clear their own positions")
  end
  -- This fixture exercises city events directly, independently of the
  -- bridge geometry. Only scripts advance the local objective variables.
  for _,answer in ipairs({false,true}) do
    local game=session()
    local p=game.player
    game:event(Story.warp,assert(field:warp(p,41,0)))
    game:finish()
    T.eq(game.scriptError,nil,"Castelia Center arrival")
    T.eq(field:objectAt(p,7,12).id,10,"globe visitor at counter")
    p.x,p.y,p.dir=7,13,"up"
    game:event(Story.talk,"actor",7,12)
    game:finish(answer)
    T.eq(game.scriptError,nil,"globe visitor dialogue")
    T.check(p.flags[0x169] and not field:objectAt(p,7,12),"visitor clears the way")
    p.y=12
    game:event(Story.talk,"wall",7,11)
    game:finish(true)
    T.check(game.battle.healed,"Castelia nurse accessible")
  end
  do
    local game=session()
    local p=game.player
    local function step(zone,x,y,dir,answer,rail)
      p.rail=rail
      p.map,p.x,p.y,p.dir="zone:"..zone,x,y,dir
      T.check(Story.step(game),"city trigger "..zone)
      game:finish(answer)
      T.eq(game.scriptError,nil,"city event "..zone)
    end
    step(31,24,48,"right")
    T.eq(p.vars[0x40af],1,"Gym entrance starts search")
    game:event(Story.warp,assert(field:warp(p,38,1)))
    game:finish()
    T.eq(game.scriptError,nil,"pier meeting")
    T.eq(p.vars[0x40d3],2,"pier complete")
    step(28,24,0,"up",nil,4)
    T.check(not p.services.objects["zone:28"][10],"stationary rail pose stays in map data")
    T.check(require("src.core.game5.Services").valid(p,game.battle,field),"rail event remains saveable")
    T.eq(p.vars[0x40af],2,"pursuit after pier")
    local opponents={}
    function game:fight(kind,options)
      opponents[#opponents+1]=options.trainerId
      return "win"
    end
    step(31,10,35,"up",true)
    T.eq(p.vars[0x40d9],1,"building opened after battle")
    T.eq(opponents[1],552,"building guard")
    game:event(Story.warp,assert(field:warp(p,56,0)))
    game:finish()
    T.eq(game.scriptError,nil,"building arrival")
    step(56,7,10,"up")
    T.eq(p.vars[0x40d9],2,"building objective complete")
    T.eq(p.inventory[188],1,"building reward")
    game:event(Story.warp,assert(field:warp(p,29,0)))
    game:finish()
    T.eq(game.scriptError,nil,"Castelia switch initialization")
    for _,button in ipairs({{32,29,6},{38,25,8},{44,29,7},{44,21,4},{38,17,1},
        {26,17,0},{20,21,2},{20,29,9},{26,25,5},{32,21,3}}) do
      step(29,button[1],button[2],"up")
      T.eq(p.vars[0x4000+button[3]],1,"activated switch")
    end
    T.same(opponents,{552,199,200},"trap trainers")
    for i=0,9 do T.check(field.gates and field.gates[i],"gate "..i) end
    p.x,p.y,p.dir=32,5,"up"
    game:event(Story.talk,"actor",32,4)
    game:finish()
    T.eq(game.scriptError,nil,"third leader")
    T.eq(opponents[4],22,"third leader roster")
    T.check(p.badges[3] and p.inventory[403]==1,"third badge and machine")
    game:event(Story.warp,assert(field:warp(p,31,2)))
    game:finish()
    T.eq(game.scriptError,nil,"Gym exit")
    T.eq(p.vars[0x40af],5,"post-badge call")
    game:event(Story.warp,assert(field:warp(p,32,4)))
    game:finish()
    T.eq(field.activeStreet,32,"north street before gate")
    game:event(Story.warp,assert(field:warp(p,51,0)))
    game:finish()
    T.eq(field.activeStreet,nil,"north gate releases actors")
    step(51,5,9,"up")
    T.eq(p.vars[0x40ac],2,"north gate rival")
    game:event(Story.warp,assert(field:warp(p,326,1)))
    game:finish()
    T.eq(game.scriptError,nil,"Route 4 entrance")
    step(326,430,585,"up")
    T.eq(p.vars[0x409c],2,"Route 4 call")
    T.same(opponents,{552,199,200,22,507,403},"northbound opponents")
    game:event(Story.warp,assert(field:warp(p,90,1)))
    game:finish()
    step(90,5,10,"up")
    T.eq(p.vars[0x40c2],1,"Route 4 gate")
    game:event(Story.warp,assert(field:warp(p,62,0)))
    game:finish()
    T.eq(game.scriptError,nil,"Nimbasa initial state")
    step(62,429,471,"up")
    T.eq(opponents[7],279,"Day Care rescue")
    T.eq(p.vars[0x4089],1,"rescue complete")
    T.eq(p.inventory[450],1,"bicycle obtained")
    step(62,422,460,"up")
    T.eq(p.vars[0x40d6],1,"station visitor")
    T.eq(p.inventory[465],1,"visitor reward")
    -- Exercise the command boundary separately from the activity UI.
    local api=require("src.core.game5.activities.Musical")
    local available,selectMon,dress=api.available,api.select,api.dress
    api.available=function() return nil,"missing outfit data" end
    api.select,api.dress=function() error("unexpected selection") end,function() error("unexpected dress") end
    p.x,p.y,p.dir=391,437,"left"
    T.check(Story.step(game),"Musical invitation")
    game:finish()
    T.check(game.scriptError and game.scriptError:find("missing outfit data",1,true),
      game.scriptError or "Musical requires data")
    T.check(p.map=="zone:62" and p.vars[0x4089]==1 and not p.inventory[578],
      "missing data restores scene and reward")
    local attempts=0
    api.available=function() return true end
    api.select=function()
      attempts=attempts+1
      if attempts==1 then return false end
      return 1
    end
    api.dress=function(_,index)
      T.eq(index,1,"performer index conversion")
      return 1
    end
    step(62,391,437,"left")
    api.available,api.select,api.dress=available,selectMon,dress
    T.eq(attempts,2,"performer cancellation loops")
    T.eq(p.map,"zone:77","escort enters lobby")
    T.eq(p.inventory[578],1,"Prop Case granted once")
    T.eq(p.vars[0x4089],2,"Musical lesson")
    local original=p.services.objects["zone:62"][11]
    local exit=assert(field:warp(p,62,6))
    T.eq(p.services.objects["zone:62"][11],original,"landing preview leaves actors untouched")
    game:event(Story.warp,exit)
    game:finish()
    T.eq(game.scriptError,nil,"Musical exit")
    T.eq(p.vars[0x4089],3,"family scene")
    game.season=1
    game:event(Story.warp,assert(field:warp(p,64,0)))
    game:finish()
    T.eq(game.scriptError,nil,"amusement park arrival")
    T.eq(p.vars[0x4020],15,"seasonal rider")
    step(64,22,14,"right",false)
    T.check(table.concat(game.lines,","):find("205.0,205.1,205.2",1,true),"ride dialogue order")
    T.eq(opponents[#opponents],89,"Ferris wheel opponent")
    T.eq(p.vars[0x408e],1,"ride objective complete")
    T.check(p.flags[553] and p.flags[699],"wheel actors depart")
    -- Test the leader's own script independently of the coaster controls.
    p.map,p.x,p.y,p.dir="zone:63",28,5,"up"
    game:event(Story.talk,"actor",28,4)
    game:finish()
    T.eq(game.scriptError,nil,"fourth leader")
    T.eq(opponents[#opponents],23,"fourth leader roster")
    T.check(p.badges[4] and p.inventory[399]==1,"fourth badge and machine")
    T.eq(p.vars[0x4093],1,"Route 5 objective")
    game:event(Story.warp,assert(field:warp(p,329,0)))
    game:finish()
    T.eq(game.scriptError,nil,"Route 5 entry")
    function game:fight(kind,options)
      opponents[#opponents+1]=options.trainerId
      if options.trainerId==401 then
        T.eq(options.allyTrainerId,90,"Route 5 ally")
        T.eq(options.secondTrainerId,402,"Route 5 second opponent")
      end
      return "win"
    end
    p.party[1].hp=8
    step(329,372,439,"left")
    T.eq(p.vars[0x4093],2,"Route 5 battle objective")
    T.eq(opponents[#opponents],401,"Route 5 paired battle")
    p.x,p.y,p.dir=339,433,"left"
    T.check(Story.step(game),"Route 5 bridge meeting")
    local cues={}
    for _=1,160 do
      if not game.script then break end
      if game.mode=="drawbridge" then
        T.check(Scenes.active(game.mode) and not game.cover and not game.blackHold,
          "bridge scene visible")
        T.eq(p.vars[0x4093],2,"bridge locked during scene")
        local deadline=game.since+game.duration
        Scenes.update(game,1/60,true)
        T.eq(game.mode,"drawbridge","scene cannot be skipped")
        cues[#cues+1]=math.floor((deadline-game.drawbridge.started)*30+0.5)
        game.time=deadline
        Scenes.update(game,1/60,false)
      elseif Scenes.active(game.mode) then Scenes.update(game,1/60,true)
      else game:resume() end
    end
    T.eq(game.scriptError,nil,"bridge lowering")
    T.same(cues,{39,340,451},"drawbridge cue boundaries")
    T.check(not game.script and not game.drawbridge,"bridge returns to field")
    T.eq(p.vars[0x4093],3,"Route 5 bridge open")
    T.check(p.flags[566] and p.flags[567] and not p.flags[565],"bridge departures")
    step(96,204,432,"left")
    T.check(p.vars[0x408f]==1 and p.flags[554],"Driftveil welcome")
    local function enter(id,anchor)
      game:event(Story.warp,assert(field:warp(p,id,anchor)))
      game:finish()
      T.eq(game.scriptError,nil,"arrival in "..id)
    end
    game:event(Story.warp,{map="zone:191",x=185,y=448,dir="down",seamless=true})
    game:finish()
    step(191,167,474,"down")
    enter(192,0)
    T.eq(p.vars[0x408b],1,"cold storage entrance")
    step(192,6,8,"left",true)
    T.eq(p.vars[0x408b],2,"enter container")
    enter(193,0)
    T.eq(p.vars[0x408b],3,"container confrontation")
    for i,id in ipairs({5,7,9,10}) do
      local a=p.services.objects[p.map][id]
      p.x,p.y,p.dir=a.x,a.y+1,"up"
      game:event(Story.talk,"actor",a.x,a.y)
      game:finish()
      T.eq(game.scriptError,nil,"container battle "..i)
      T.eq(opponents[#opponents],({81,278,276,610})[i],"container opponent")
      T.eq(p.vars[0x408b],i==4 and 8 or 3+i,"container progress")
    end
    T.eq(p.vars[0x408f],2,"return to Gym")
    enter(192,1)
    enter(191,0)
    game:event(Story.warp,{map="zone:96",x=185,y=447,dir="up",seamless=true})
    game:finish()
    step(96,206,405,"right")
    T.eq(p.vars[0x408f],3,"Gym forecourt")
    -- Check the leader separately from lift routing. Damage only the
    -- script reader on the way down to exercise arrival rollback.
    enter(98,0)
    p.x,p.y,p.dir=9,4,"up"
    game.cart={member=function(_,path,id)
      if id==194 then return words(0xfd13) end
      return cart:member(path,id)
    end}
    game:event(Story.talk,"actor",9,3)
    game:finish()
    T.check(game.scriptError and game.scriptError:find("#194 entry 15",1,true)
      and p.map=="zone:98" and not p.liftHeight and p.x==9 and p.y==4,"lift rollback")
    game.cart=cart
    p.map,p.x,p.y,p.dir,p.liftHeight="zone:97",15,6,"up",-944
    game:event(Story.talk,"actor",15,5)
    game:finish()
    T.eq(game.scriptError,nil,"fifth leader")
    T.eq(opponents[#opponents],24,"fifth leader roster")
    T.check(p.badges[5] and p.vars[0x408f]==4 and p.vars[0x409a]==1 and p.flags[598],
      "fifth badge and upstairs actor departure")
    p.liftHeight=nil
    step(96,164,404,"left")
    T.eq(opponents[#opponents],491,"west exit battle")
    game:event(Story.warp,{map="zone:194",x=107,y=351,dir="up",seamless=true})
    game:finish()
    T.eq(game.scriptError,nil,"cave approach")
    local zone=field:zone(p.map)
    T.eq(Opening.warp(p,zone,0).y,337,"covered entrance")
    T.eq(zone.warps[0].y,339,"original cave warp preserved")
    p.x,p.y=107,340
    game:event(Story.talk,"actor",107,339)
    game:finish()
    T.eq(game.scriptError,nil,"remove web")
    T.check(p.vars[0x409a]==2 and p.flags[583] and not field:objectAt(p,107,339),
      "web clears before passage")
    game:event(Story.warp,assert(field:tile(p,107,339)))
    game:finish()
    T.check(not game.scriptError and p.map=="zone:195" and p.x==7 and p.y==59,
      "uncovered cave warp")
    -- Probe each event rectangle independently from stone traversal.
    for i,a in ipairs({{7,54,"up"},{16,41,"up"},{33,25,"right"},
        {38,41,"right"},{66,13,"right"}}) do
      step(195,a[1],a[2],a[3],true)
      T.eq(p.vars[0x409b],i,"cave event ordering")
    end
    T.eq(opponents[#opponents],218,"cave exit battle")
    T.check(p.flags[584] and p.flags[585],"cave actors depart")
    p.services.stones={map=p.map,[0]={x=12,y=39}}
    enter(107,5)
    T.eq(p.services.stones,nil,"new map clears stones")
    p.seen={["495"]=true,["599"]=true}
    step(107,103,302,"up")
    T.check(p.dexUpgrade and p.vars[0x4099]==1 and not p.postgame,"regional upgrade")
    T.check(table.concat(game.lines,","):find("112.1,112.2,112.4",1,true),"seen species branch")
    T.check(p.flags[780],"second tower visitor initially absent")
    local serializer=require("src.core.SaveSerializer")
    for progress=0,2 do
      for _,value in ipairs({true,false,"absent"}) do
        local old={stage=5,map="zone:342",flags={},vars={[0x40d2]=progress}}
        if value~="absent" then old.flags[780]=value end
        local loaded=Opening.restore(serializer.decode(serializer.encode(old)))
        local expected=value
        if value=="absent" then expected=progress==0 and true or nil end
        T.eq(loaded.flags[780],expected,"preserve later tower visitor")
      end
    end
    -- Simulate an older save missing the initial hide flag. Staircase
    -- traversal and cannon movement are covered by the field fixtures.
    p.flags[780]=nil
    enter(342,0)
    step(342,16,17,"up")
    T.eq(field:tile(p,16,11),"floor","bell interaction tile reachable")
    p.x,p.y,p.dir=16,11,"up"
    game:event(Story.talk,"sign",16,10)
    game:finish(false)
    T.check(not game.scriptError and not p.flags[686] and p.vars[0x40ba]==1,"bell declined")
    game:event(Story.talk,"sign",16,10)
    for _=1,20 do
      if field.scriptProp or not game.script then break end
      if Scenes.active(game.mode) then Scenes.update(game,1/60,true) else game:resume(true) end
    end
    T.check(field.scriptProp and field.scriptProp.id==290 and game.duration==246/30,
      "tower bell animation")
    game:finish(true)
    T.check(not game.scriptError and not field.scriptProp and p.flags[686]
      and p.vars[0x40ba]==2,"tower bell completed")
    p.map,p.x,p.y,p.dir="zone:107",78,269,"up"
    game:event(Story.warp,assert(field:tile(p,78,268)))
    game:finish()
    T.eq(p.map,"zone:108","sixth Gym door")
    p.x,p.y,p.dir=15,6,"up"
    game:event(Story.talk,"actor",15,5)
    game:finish()
    T.eq(opponents[#opponents],25,"sixth leader roster")
    T.check(p.badges[6] and p.vars[0x4099]==2,"sixth badge")
    p.party={{id=495,hp=0},{id=504,hp=10}}
    local named
    function game.battle:name(id) named=id return text:get(70,id,false) end
    p.x,p.y,p.dir=14,39,"down"
    game:event(Story.warp,assert(field:tile(p,14,40)))
    game:finish()
    T.eq(game.scriptError,nil,"sixth Gym exit")
    T.check(p.map=="zone:107" and p.vars[0x4099]==3 and p.flags[804],"rival departure")
    T.eq(named,504,"first able member")
  end
  do
    -- Prepared winter arrivals. Terrain traversal is covered separately.
    local game=session()
    local p=game.player
    p.season,game.season=4,4
    p.vars[0x40b4],p.vars[0x4099]=1,3
    p.flags[581],p.flags[687]=true,true
    p.party={{id=495,hp=0},{id=504,hp=10,nickname="Test",friendship=70}}
    function game:fight(_,opts)
      T.eq(opts.trainerId,539,"mountain rival")
      return "win"
    end
    for _,pos in ipairs({{198,144,208,"up"},{200,4,52,"up"},{202,52,13,"right"}}) do
      p.map,p.x,p.y,p.dir="zone:"..pos[1],pos[2],pos[3],pos[4]
      T.check(Story.step(game),"mountain trigger")
      game:finish()
      T.eq(game.scriptError,nil,"mountain script "..pos[1])
    end
    T.check(p.vars[0x40b4]==2 and p.flags[658] and p.vars[0x4096]==1 and p.vars[0x40bb]==1,
      "mountain events complete")
    p.x,p.y,p.dir=60,14,"right"
    game:event(Story.warp,assert(field:tile(p,61,14)))
    game:finish(true)
    T.check(not game.scriptError and p.map=="zone:113" and p.vars[0x4097]==2 and p.flags[579],
      game.scriptError or "winter city arrival")
    T.check(table.concat(game.lines,","):find("118.0,118.1,118.3,118.4,118.7",1,true),
      "first able member friendship threshold and edition")
  end
  for _,abort in ipairs({true,false}) do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:213",16,21,"right"
    p.vars[0x40a7]=8
    T.check(Story.step(game),"summit trigger")
    local cues=0
    for _=1,320 do
      if not game.script then break end
      if game.mode=="summit" then
        cues=cues+1
        if abort then game.summit.error="test interruption" end
        Scenes.update(game,0,true)
        T.eq(game.mode,"summit","summit input lock")
        game.time=game.since+game.duration
        Scenes.update(game,game.duration)
      elseif Scenes.active(game.mode) then Scenes.update(game,1/60,true)
      else game:resume(true) end
    end
    T.check(not game.script and not game.summit,"summit scene released")
    if abort then
      T.check(game.scriptError and game.scriptError:find("0x0154",1,true)
        and p.map=="zone:213" and p.x==15 and p.vars[0x40a7]==8,"summit abort rollback")
    else
      T.check(not game.scriptError and cues==4 and p.map=="zone:205" and p.x==179
        and p.y==146 and p.vars[0x40a7]==9 and p.vars[0x409d]==1,
        game.scriptError or "summit return and next objective")
    end
  end
  for _,abort in ipairs({true,false}) do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:165",14,24,"down"
    p.vars[0x409d],p.vars[0x409e],p.vars[0x40bd]=2,1,1
    game:event(function(self)
      local _,err=Script.run(self,field:zone(p.map),1)
      self.scriptError=err
    end)
    local played=false
    for _=1,320 do
      if not game.script then break end
      if game.mode=="departure" then
        if not played then
          Scenes.update(game,0,true)
          T.eq(game.mode,"departure","departure input lock")
          played=true
        end
        if abort then field.departure.error="interrupted" end
        game.time=game.since+game.duration
        Scenes.update(game,game.duration)
      elseif Scenes.active(game.mode) then
        game.time=game.time+1/60
        Scenes.update(game,1/60,true)
      else game:resume(true) end
    end
    T.check(played and not game.script and not field.departure,game.scriptError or "departure released")
    if abort then
      T.check(game.scriptError and game.scriptError:find("0x01A1",1,true)
        and p.map=="zone:165" and p.x==14 and p.y==24 and not p.vars[0x409f],"departure rollback")
    else
      T.check(not game.scriptError and p.map=="zone:158" and p.x==61 and p.y==32
        and p.vars[0x409f]==1,game.scriptError or "return from castle")
    end
  end
  do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:16",644,586,"up"
    p.vars[0x4092],p.vars[0x409f],p.vars[0x409d]=6,1,2
    p.flags[563]=true
    T.check(Story.step(game,{x=644,y=587}),"museum return")
    local actor
    for _=1,320 do
      if not game.script then break end
      if game.mode=="departure" then
        actor=field.departure.id
        game.time=game.since+game.duration
        Scenes.update(game,game.duration)
      elseif Scenes.active(game.mode) then Scenes.update(game,1/60,true)
      else game:resume(true) end
    end
    T.check(actor==11 and not game.script and not game.scriptError and p.flags[739] and p.flags[614]
      and p.vars[0x4092]==7,game.scriptError or "Route 8 unlock on museum return")
    field:clearAnimation()
    p.map,p.x,p.y,p.dir="zone:254",16,50,"up"
    p.party[1].hp=30
    T.check(Story.step(game),"bridge encounter")
    game:finish()
    T.check(not game.scriptError and p.vars[0x40a4]==1 and p.flags[838] and p.flags[806],
      game.scriptError or "bridge actors leave")
    p.defeatedTrainers={[543]=true,[544]=true,[545]=true}
    p.flags[0xac0]=nil
    p.y=158
    game:event(function() T.check(Script.enter(game,field:zone(p.map)),"bridge re-entry") end)
    game:finish()
    T.check(not p.defeatedTrainers[544] and not p.defeatedTrainers[545] and p.defeatedTrainers[543],
      "bridge rematches affect only the designated trainers")
    Story.clearStreet(game)
    field:clearAnimation()
  end
  do
    local game=session()
    local p=game.player
    for i,pos in ipairs({{395,175,"right"},{418,167,"up"},{418,162,"up"}}) do
      p.map,p.x,p.y,p.dir="zone:120",unpack(pos)
      T.check(Story.step(game),"city approach")
      game:finish()
      T.check(p.vars[0x40a8]==i and not p.flags[620],"door remains guarded")
    end
    game:event(Story.warp,assert(field:tile(p,418,159)))
    game:finish()
    T.check(p.map=="zone:123" and p.vars[0x40a8]==4 and p.flags[620],"door guard released")
    local dragons=require("src.core.game5.field.Dragons")
    local previous
    for _,anchor in ipairs({3,2}) do
      game:event(Story.warp,assert(field:warp(p,120,anchor)))
      game:finish()
      T.check(not field:objectAt(p,405,145),"Gym landing unoccupied")
      p.x,p.y,p.dir=405,145,"up"
      game:event(Story.warp,assert(field:tile(p,405,144)))
      game:finish()
      T.eq(game.scriptError,nil,"dragon Gym entry")
      T.check(p.map=="zone:121" and p.x==27 and p.y==49 and p.vars[0x4020]==180,
        "dragon Gym landing and leader")
      T.check(p.services.dragons~=previous and dragons.valid(p.services.dragons),"fresh dragon state")
      previous=p.services.dragons
    end
    -- Exercise the leader script separately from the arm puzzle.
    p.x,p.y,p.dir=27,3,"up"
    function game:fight(_,options)
      T.eq(options.trainerId,133,"eighth leader roster")
      return "win"
    end
    game:event(Story.talk,"actor",27,2)
    game:finish()
    T.eq(game.scriptError,nil,"eighth leader")
    T.check(p.badges[8],"eighth badge")
  end
  do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.rail,p.dir="zone:121",0,0,41,"down"
    function game:fight(kind,options)
      T.eq(options.trainerId,274,"rail trainer")
      return "win"
    end
    T.check(Story.step(game),"trainer trigger on line 41")
    local visited={}
    for _=1,160 do
      if not game.script then break end
      if game.mode=="walkscene" then
        local pose=field:pose(p)
        for _,actor in ipairs(pose.list) do
          if actor.id==9 then
            T.check(actor.rail==40 and actor.y==0 and actor.dir=="up","trainer stays in lane")
            visited[actor.x]=true
          end
        end
        Scenes.update(game,1/60)
      elseif Scenes.active(game.mode) then Scenes.update(game,1/60,true)
      else game:resume(true) end
    end
    local a=p.services and p.services.objects[p.map] and p.services.objects[p.map][9]
    T.check(not game.scriptError and not game.script and visited[1] and visited[2] and visited[3],
      game.scriptError or "rail movement order")
    T.check(a and a.x==3 and a.y==0 and a.rail==40 and a.dir=="up" and p.vars[0x40a9]==1,
      "trainer commits distance 3 facing up")
    field:clearAnimation()
  end
  for i=1,6 do
    local game=session()
    local p=game.player
    p.x=787+i
    local count=(i-1)%3+1
    for j=2,count do p.party[j]={id=504} end
    T.check(Story.step(game),"trigger before encounter")
    T.eq(p.vars[0x407c],1,"pending objective")
    game:finish(true)
    T.eq(game.scriptError,nil,"Route 1 event")
    T.eq(p.vars[0x407c],2,"completion")
    T.check(p.flags[0x203],"friends depart")
    local expected=({"349.20","349.19","349.18"})[count]
    T.check(table.concat(game.lines,","):find("349.16,"..expected..",349.21,349.23,349.24,198.3,198.2,198.1,192.0,192.1,192.2,192.3,192.4,349.25",1,true),
      "party branch and call order: "..table.concat(game.lines,","))
    Opening.sync(p)
    p.y=678
    T.check(not Story.step(game),"no replay on return")
    if i==1 then
      game:event(Story.warp,{map="zone:397",x=790,y=671,dir="up",seamless=true})
      game:finish()
      T.eq(p.map,"zone:397","next zone")
      T.eq(game.scriptError,nil,"zone initialization")
      p.x,p.y,p.dir=796,659,"up"
      game:event(Story.talk,"actor",796,658)
      game:finish()
      T.eq(game.scriptError,nil,"scripted entrance")
      T.eq(p.map,"zone:398","entered Center")
      T.check(p.flags[520] and p.vars[0x407a]==1,"professor cleared exterior landing")
      T.eq(p.vars[0x407b],1,"heal required")
      T.check(not field:objectAt(p,7,18),"interior landing clear after choreography")
      if p.vars[0x407b]==1 then
        T.eq(p.x,7,"lined up with counter")
        T.eq(p.y,12,"in front of counter")
        for _,answer in ipairs({false,true}) do
          game:event(Story.talk,"wall",7,11)
          game:finish(answer)
          T.eq(game.scriptError,nil,"counter interaction")
          T.eq(p.vars[0x407b],answer and 3 or 1,"heal gates continuation")
        end
        T.check(game.battle.healed and p.flags[511],"healed and interior actor hidden")
        local exit=field:warp(p,397,0)
        T.check(exit and exit.x==796 and exit.y==658,"unblocked return warp")
        if exit then
          game:event(Story.warp,exit)
          game:finish()
          T.eq(game.scriptError,nil,"return to town")
          T.eq(p.vars[0x407a],2,"arrival script runs once")
          function game:fight(kind,options)
            T.eq(options.trainerId,64,"plaza opponent read from script")
            T.eq(p.vars[0x407a],2,"plaza remains pending during battle")
            self.mode="battle"
            return coroutine.yield()
          end
          p.x,p.y,p.dir=792,657,"left"
          T.check(Story.step(game),"plaza trigger")
          game:finish("win")
          T.eq(game.scriptError,nil,"plaza script")
          T.eq(p.vars[0x407a],3,"win completes plaza")
          T.check(p.flags[0x20b] and not p.flags[0x27e],"crowd removed after battle")
          p.map,p.x,p.y,p.dir="zone:319",754,648,"left"
          T.check(Story.step(game),"second call trigger")
          game:finish()
          T.eq(game.scriptError,nil,"second call")
          T.check(p.runningShoes and p.vars[0x407d]==1,"shoes and stage after call")
          function game:fight(kind,options)
            T.eq(options.trainerId,498,"starter-specific rival team")
            return "win"
          end
          p.x,p.y,p.dir=786,613,"up"
          T.check(Story.step(game),"rival trigger")
          game:finish()
          T.eq(game.scriptError,nil,"rival event")
          T.eq(p.vars[0x407d],2,"rival defeated")
          p.map,p.x,p.y,p.dir="zone:15",9,3,"up"
          function game:fight(kind,options)
            T.eq(options.trainerId,287,"school opponent by starter")
            return "win"
          end
          game:event(Story.talk,"actor",9,2)
          game:finish(true)
          T.eq(game.scriptError,nil,"school event")
          T.check(p.flags[0x21a] and not p.flags[0x21b] and p.flags[0xc0],"school opens leader interaction")
          T.eq(p.inventory[155],3,"school reward")
          p.map,p.x,p.y,p.dir="zone:6",788,588,"up"
          game:event(Story.talk,"actor",788,587)
          game:finish()
          T.eq(game.scriptError,nil,"Gym door")
          T.check(p.flags[0x21b],"leader cleared Gym door")
          local gym=assert(field:warp(p,7,0))
          game:event(Story.warp,gym)
          game:finish()
          T.eq(game.scriptError,nil,"Gym entry scripts")
          T.eq(p.map,"zone:7","Gym map")
          T.eq(p.vars[0x4082],1,"warp landing starts guide without backtracking")
          for _,step in ipairs({{9,36,1},{15,36,2},{9,26,3},{12,16,4},{12,6,5}}) do
            p.x,p.y,p.dir=step[1],step[2],"up"
            T.check(Story.step(game),"Gym trigger at "..p.y)
            game:finish()
            T.eq(game.scriptError,nil,"Gym step "..p.y)
            T.eq(p.vars[0x4082],step[3],"puzzle stage")
          end
          T.eq(p.inventory[30],1,"Gym guide reward")
          function game:fight(kind,options)
            T.eq(options.trainerId,11,"Gym opponent")
            return "win"
          end
          p.x,p.y,p.dir=12,4,"up"
          game:event(Story.talk,"actor",12,3)
          game:finish()
          T.eq(game.scriptError,nil,"Gym battle and award")
          T.check(p.badges[1] and p.inventory[410]==1,"badge and TM")
          game:event(Story.warp,assert(field:warp(p,6,5)))
          game:finish()
          T.eq(game.scriptError,nil,"escort after badge")
          T.eq(p.map,"zone:10","chained warps")
          T.eq(p.inventory[420],1,"machine granted by lab")
          T.eq(p.vars[0x4094],1,"next field objective")
          T.eq(p.services.objects["zone:9"][2].x,5,"actor moved away from return warp")
          T.check(p.flags[541],"escort hidden before return")
          game:event(Story.warp,assert(field:warp(p,152,2)))
          game:finish()
          T.eq(game.scriptError,nil,"Dreamyard arrival")
          local foes={}
          function game:fight(kind,options)
            foes[#foes+1]=options.trainerId
            return "win"
          end
          for _,step in ipairs({{23,26,2},{25,23,3},{27,14,4}}) do
            p.x,p.y,p.dir=step[1],step[2],"up"
            T.check(Story.step(game),"Dreamyard trigger "..step[3])
            game:finish()
            T.eq(game.scriptError,nil,"Dreamyard script")
            T.eq(p.vars[0x4094],step[3],"Dreamyard order")
          end
          T.same(foes,{293,308},"Dreamyard opponents")
          p.map,p.x,p.y,p.dir="zone:10",11,7,"down"
          game:event(Story.talk,"actor",11,8)
          game:finish(true)
          T.eq(game.scriptError,nil,"lab handoff")
          T.check(p.cgear and p.vars[0x4094]==5,"offline gear")
          local route3={map="zone:321",x=750,y=575,dir="up",seamless=true}
          game:event(Story.warp,route3)
          game:finish()
          T.eq(game.scriptError,nil,"Route 3 entry")
          T.eq(p.vars[0x4020],0xd1,"Black edition branch")
          p.party[1].hp=8
          for n=1,2 do
            if n==2 then p.party[2]={id=504,hp=8} end
            p.x,p.y,p.dir=741,564,"left"
            T.check(Story.step(game),"Route 3 twins")
            game:finish()
            T.eq(game.scriptError,nil,"party size gate")
            T.eq(p.vars[0x407e] or 0,n-1,"twins require two healthy party members")
          end
          p.x,p.y,p.dir=717,564,"left"
          T.check(Story.step(game),"Route 3 rival")
          game:finish()
          T.eq(game.scriptError,nil,"rival and pursuit")
          T.same(foes,{293,308,18,56},"opponents in story order")
          T.eq(p.vars[0x4095],1,"pursuit starts after battle")
          game:event(Story.warp,route3)
          game:finish()
          T.eq(game.scriptError,nil,"Route 3 re-entry")
          local actors=p.services.objects["zone:321"]
          T.check(actors and actors[6] and actors[6].x==720 and actors[6].y==563
            and actors[4].x==720 and actors[4].y==564,"actors await pursuit")
          for _,accept in ipairs({false,true}) do
            p.x,p.y,p.dir=680,555,"up"
            T.check(Story.step(game),"cave invitation")
            game:finish(accept)
            T.eq(game.scriptError,nil,"cave invitation response")
            T.eq(p.vars[0x4095],accept and 3 or 2,"pursuit choice")
          end
          game:event(Story.warp,assert(field:warp(p,324,0)))
          game:finish()
          T.eq(game.scriptError,nil,"cave arrival")
          function game:fight(kind,options)
            foes[#foes+1]=options.trainerId
            if options.trainerId==62 then
              T.eq(options.allyTrainerId,56,"partner from starter branch")
              T.eq(options.secondTrainerId,63,"second opponent")
            end
            return "win"
          end
          p.x,p.y,p.dir=25,5,"left"
          T.check(Story.step(game),"cave encounter")
          game:finish()
          T.eq(game.scriptError,nil,"paired cave battle")
          T.same(foes,{293,308,18,56,294,62},"single before multi")
          T.eq(p.vars[0x4095],4,"cave victory")
          game:event(Story.warp,assert(field:warp(p,321,3)))
          game:finish()
          T.eq(game.scriptError,nil,"cave exit")
          p.x,p.y,p.dir=716,565,"down"
          T.check(Story.step(game),"reunion")
          game:finish()
          T.eq(game.scriptError,nil,"reunion gift")
          T.eq(p.vars[0x4095],5,"reunion complete")
          T.eq(p.inventory[14],3,"reunion reward")
          p.x,p.y,p.dir=719,582,"right"
          T.check(Story.step(game),"Route 3 south")
          game:finish()
          T.eq(game.scriptError,nil,"Route 3 south encounter")
          T.eq(p.vars[0x407e],2,"Route 3 complete")
          for _,dest in ipairs({{27,0},{16,10}}) do
            game:event(Story.warp,assert(field:warp(p,unpack(dest))))
            game:finish()
            T.eq(game.scriptError,nil,"gate to city")
          end
          for _,step in ipairs({{665,600,"left",1},{644,582,"up",2}}) do
            p.x,p.y,p.dir=step[1],step[2],step[3]
            T.check(Story.step(game),"city encounter")
            game:finish(true)
            T.eq(game.scriptError,nil,"city script")
            T.eq(p.vars[0x4092],step[4],"city objective order")
          end
          T.eq(foes[#foes],65,"museum opponent")
          for _,dest in ipairs({{17,0},{18,0}}) do
            game:event(Story.warp,assert(field:warp(p,unpack(dest))))
            game:finish()
            T.eq(game.scriptError,nil,"museum and Gym entry")
            if dest[1]==17 then
              p.x,p.y,p.dir=12,23,"up"
              T.check(Story.step(game),"museum tour")
              game:finish()
              T.eq(game.scriptError,nil,"tour")
              T.eq(p.vars[0x4084],1,"tour completed")
            end
          end
          T.eq(p.vars[0x408a],1,"library guide")
          for _,step in ipairs({{4,10,1},{6,18,2},{4,10,3},{6,3,4,"actor"},
              {6,2,5},{13,18,6},{13,11,6,"actor"},{13,10,7}}) do
            p.x,p.y,p.dir=step[1],step[2]+1,"up"
            game:event(Story.talk,step[4] or "sign",step[1],step[2])
            game:finish(true)
            T.eq(game.scriptError,nil,"library script")
            T.eq(p.vars[0x408a],step[3],"library stage "..step[3])
            if step[1]==13 and step[2]==11 then
              T.check(p.x==12 and p.y==12,"trainer 87 uses current position after re-entry")
              local trainer=field:objectAt(p,14,12)
              T.check(trainer and trainer.id==2 and not field:objectAt(p,13,11),
                "trainer 87 steps away from final book")
            end
            if step[1]==13 and step[2]==18 then
              for _,exit in ipairs({{17,1},{18,0}}) do
                game:event(Story.warp,assert(field:warp(p,unpack(exit))))
                game:finish()
                T.eq(game.scriptError,nil,"leaving and resuming shelf puzzle")
                T.eq(p.vars[0x408a],6,"puzzle progress on re-entry")
              end
            end
          end
          T.check(p.flags[0x80] and p.flags[0x81],"both puzzle trainers defeated")
          local signs=p.services.signs and p.services.signs["zone:18"]
          T.check(signs and signs[22].x==14 and signs[25].x==17,"shelf moved")
          game:event(Story.warp,assert(field:warp(p,19,0)))
          game:finish()
          T.eq(game.scriptError,nil,"leader room")
          p.x,p.y,p.dir=5,11,"up"
          game:event(Story.talk,"actor",5,10)
          game:finish()
          T.eq(game.scriptError,nil,"second leader")
          T.eq(foes[#foes],21,"leader opponent")
          T.check(p.badges[2] and p.inventory[394]==1,"second badge and machine")
          for _,dest in ipairs({{18,1},{17,1}}) do
            game:event(Story.warp,assert(field:warp(p,unpack(dest))))
            game:finish()
            T.eq(game.scriptError,nil,"leave Gym")
          end
          p.x,p.y,p.dir=12,9,"down"
          T.check(Story.step(game),"museum incident")
          game:finish()
          T.eq(game.scriptError,nil,"museum incident script")
          T.eq(p.vars[0x4084],3,"museum incident complete")
          game:event(Story.warp,assert(field:warp(p,16,11)))
          game:finish()
          T.eq(game.scriptError,nil,"outside museum")
          T.eq(p.vars[0x4092],4,"pursuit objective")
          game:event(Story.warp,{map="zone:154",x=607,y=598,dir="left",seamless=true})
          game:finish()
          p.x,p.y,p.dir=592,584,"left"
          T.check(Story.step(game),"forest approach")
          game:finish()
          T.eq(game.scriptError,nil,"forest approach script")
          T.eq(p.vars[0x408d],1,"pursuit enters forest")
          game:event(Story.warp,assert(field:warp(p,155,0)))
          game:finish()
          T.eq(game.scriptError,nil,"forest entrance")
          for _,step in ipairs({{73,71,"up",0},{60,73,"up",1},{46,74,"left",2},
              {22,53,"right",3},{43,33,"up",4}}) do
            if step[4]==4 then
              T.check(not field:objectAt(p,43,37),"forest approach starts clear")
              local old={stage=5,map=p.map,flags={},vars=p.vars}
              Opening.restore(old)
              Opening.restore(old)
              T.check(old.flags[551] and old.flags[636] and old.vars[0x40aa]==3,
                "older checkpoint restores only the pending actors")
              old.flags[551]=false
              Opening.restore(old)
              T.eq(old.flags[551],false,"explicit visibility preserved")
            end
            p.x,p.y,p.dir=step[1],step[2],step[3]
            T.check(Story.step(game),"forest trigger")
            if step[4]==4 then
              for _=1,160 do
                if not game.script or not p.flags[551] and not p.flags[636] then break end
                if Scenes.active(game.mode) then Scenes.update(game,1/60,true) else game:resume() end
              end
              T.check(not p.flags[551] and not p.flags[636],"script reveals both actors")
            end
            game:finish()
            T.eq(game.scriptError,nil,"forest pursuit")
            T.eq(p.vars[0x40aa] or 0,step[4],"pursuit stage")
          end
          T.eq(p.vars[0x408d],3,"forest path opens")
          Opening.restore(p)
          local completed={stage=5,map=p.map,flags={},vars=p.vars}
          Opening.restore(completed)
          T.eq(next(completed.flags),nil,"completed pursuit is not reinitialized")
          T.check(p.flags[551] and p.flags[636] and not field:objectAt(p,43,37),
            "forest approach clear after event")
          T.eq(p.vars[0x4092],5,"museum recovery")
          T.eq(require("src.core.game5.Inventory").count(p,0x243),0,"stolen item returned")
          T.eq(p.inventory[81],1,"forest reward")
        end
      end
    end
  end
  do
    local g=session()
    local p=g.player
    p.map,p.x,p.y,p.dir="zone:132",5,11,"up"
    p.vars[0x40b8]=2
    assert(Story.step(g))
    g:finish()
    T.check(p.vars[0x40b8]==3 and p.vars[0x40c0]==1 and p.flags[594],"Route 10 approach")
    p.map,p.x,p.y,p.dir="zone:355",477,118,"right"
    p.flags[594]=false
    Opening.restore(p)
    T.eq(p.flags[594],false,"explicit visibility retained")
    p.flags[594]=nil
    Opening.restore(p)
    T.check(p.flags[594],"missing approach flag recovered")
    function g:fight(_,opts)
      T.eq(opts.trainerId,588,"Route 10 rival")
      return "win"
    end
    assert(Story.step(g))
    g:finish(true)
    T.check(not g.scriptError and p.flags[594] and p.vars[0x40b8]==4 and p.inventory[29]==2,
      g.scriptError or "Route 10 reward")
    p.flags[594]=nil
    Opening.restore(p)
    T.eq(p.flags[594],nil,"later missing state retained")
  end
  -- The gate camera and model are presentation only. The badge check,
  -- refusal step, persistent open flag and transfer all come from e2.
  do
    local function run(game,observe)
      for _=1,720 do
        if not game.script then return end
        if observe then observe(game) end
        game.time=game.time+1/60
        if Scenes.active(game.mode) then Scenes.update(game,1/60) else game:resume(true) end
      end
      error("unfinished gate event")
    end
    for i=0,7 do
      local game=session()
      local p=game.player
      p.map,p.x,p.y,p.dir="zone:"..(356+i),15,8,"up"
      assert(Story.step(game))
      run(game)
      T.check(not game.scriptError and not p.flags[136+i] and p.y==9,"gate refusal "..i)
      p.badges[i+1],p.y=true,8
      assert(Story.step(game))
      local camera,prop
      run(game,function()
        camera=camera or field.gateCamera
        prop=prop or field.scriptProp
      end)
      T.check(camera and prop and prop.frames==54 and not field.gateCamera and not field.scriptProp,
        game.scriptError or "gate scene "..i)
      T.check(p.flags[136+i] and p.map=="zone:"..(357+i) and p.x==15 and p.y==20,
        game.scriptError or "gate landing "..i)
      game:event(Story.warp,assert(field:warp(p,356+i,0)))
      run(game)
      T.check(not game.scriptError and p.vars[0x4000]==1 and not field:triggerAt(p,15,8),
        game.scriptError or "open gate re-entry "..i)
      field:clearAnimation()
    end
    local g=session()
    local p=g.player
    p.map,p.rail,p.x,p.y="zone:214",13,6,-1
    assert(Story.step(g))
    local ticks=0
    run(g,function()
      local drop=g.roadTrack and g.roadTrack.drop
      if drop then
        ticks=ticks+1
        assert(drop.target.rail==13 and drop.target.x==7 and drop.target.y==-1)
      end
    end)
    T.check(not g.scriptError and ticks==32 and p.flags[758] and not p.flags[759]
      and p.vars[0x40cf]==1 and not field:triggerAt(p,6,-1),g.scriptError or "cliff demonstration")
    local saved=p.services.objects[p.map][5]
    T.check(not saved or saved.rail==21,"temporary slide does not replace the source rail")
    field:clearAnimation()
    for x=0,5 do
      local game=session()
      local hero=game.player
      hero.map,hero.rail,hero.x,hero.y,hero.dir="zone:214",60,x%5,-3,"up"
      game.banner=-1
      if x==5 then
        function field:tile(player,tx,ty,...)
          if player.map=="zone:136" and tx==32 and ty==57 then return "wall" end
          return getmetatable(self).tile(self,player,tx,ty,...)
        end
      end
      assert(Story.step(game))
      local edge,covered,visible
      run(game,function()
        local _,amount=Scenes.brightness(game)
        local pose=field:pose(hero)
        if hero.rail and pose then
          assert(pose.player.y>=-10)
          if pose.time>=56 then edge=amount==1 end
        elseif game.scriptBanner then
          local t=math.floor((game.time-game.banner)*60+0.5)
          if t==234 then covered=amount==1 end
          if t==272 then visible=amount==0 end
        end
      end)
      field.tile=nil
      T.check(edge and covered and visible and not game.scriptBanner and not game.roadTrack,
        game.scriptError or "road walk and banner timing")
      if x==5 then
        T.check(game.scriptError and game.scriptError:find("blocked League arrival",1,true)
          and hero.map=="zone:214" and hero.rail==60 and hero.x==0 and hero.y==-2
          and game.banner==-1 and not game.cover and not game.reveal,"blocked arrival rolls back")
      else
        T.check(not game.scriptError and hero.map=="zone:136" and hero.x==32 and hero.y==57
          and not hero.rail and hero.dir=="up",game.scriptError or "plaza landing")
      end
      field:clearAnimation()
    end
  end
  -- Member 272 e3. The first prompt sets a flag before jumping to the
  -- same choice used by the shorter question on the next attempt.
  for x=31,33 do
    local game=session()
    local p=game.player
    p.map,p.x,p.y,p.dir="zone:136",x,49,"up"
    game:event(function() assert(Script.enter(game,field:zone(p.map))) end)
    game:finish()
    function game:ask(prompt)
      self.question=prompt
      self.mode="confirm"
      return coroutine.yield()
    end
    for attempt=1,2 do
      p.y=48
      T.check(Story.step(game),"League entrance prompt")
      for _=1,48 do
        if not game.script or game.mode=="confirm" then break end
        if Scenes.active(game.mode) then Scenes.update(game,1/60,true) else game:resume() end
      end
      T.check(game.mode=="confirm" and game.question:find("Do you want to go in?",1,true)
        and p.flags[0x12e] and not p.vars[0x40a1],game.scriptError or "await League choice")
      game:finish(attempt==2)
      if attempt==1 then
        T.check(not game.scriptError and p.y==49 and not p.vars[0x40a1]
          and table.concat(game.lines,",")=="141.0,141.3","League refusal")
      else
        local guard=p.services.objects[p.map][0]
        T.check(not game.scriptError and p.vars[0x40a1]==1 and guard.y==48 and guard.x==(x==31 and 34 or 30)
          and table.concat(game.lines,",")=="141.0,141.3,141.1,141.2","League repeat and accept")
      end
    end
    field:clearAnimation()
  end
  -- Castle approach. The story scripts own each reveal. Continuing a
  -- later save must not recreate initial hide flags that were cleared.
  for _,row in ipairs({{264,601,0x40a5,1},{277,803,0x40dc,1},{278,617,0x40b6,5},
      {278,660,0x40b6,2},{278,661,0x40b6,2}}) do
    local zone,flag,var,phase=unpack(row)
    local p=session().player
    T.eq(p.flags[flag],true,"initial castle actor "..flag)
    p.map,p.flags[flag],p.vars[var]="zone:"..zone,false,phase-1
    Opening.restore(p)
    T.eq(p.flags[flag],false,"explicit visibility "..flag)
    p.flags[flag]=nil
    Opening.restore(p)
    T.eq(p.flags[flag],true,"legacy initial placement "..flag)
    p.flags[flag],p.vars[var]=nil,phase
    Opening.restore(p)
    T.eq(p.flags[flag],nil,"later castle placement "..flag)
  end
  do
    local function prepare()
      local game=session()
      function game.audio:play() end
      function game.audio:stopMusic() end
      return game
    end
    local function advance(game,observe)
      for _=1,1300 do
        if not game.script then return end
        if observe then observe(game) end
        if Scenes.active(game.mode) then
          if game.duration then game.time=game.since+game.duration end
          Scenes.update(game,game.duration or 1/60,game.mode=="walkscene")
        else game:resume(true) end
      end
      error("castle script stalled")
    end
    for _,abort in ipairs({true,false}) do
      local game=prepare()
      local p=game.player
      p.map,p.x,p.y,p.dir="zone:144",16,12,"up"
      assert(Story.step(game))
      advance(game,function(g)
        if g.castleRise and abort then g.castleRise.error="rise interrupted" end
      end)
      T.check(not game.castleRise and not game.duration,"rise released")
      if abort then
        T.check(game.scriptError and game.scriptError:find("rise interrupted",1,true)
          and not p.vars[0x4032] and not p.fieldSettings and not p.flags[0x97c]
          and not p.vars[0x40a2] and p.y==13,"failed rise restores the old map")
      else
        T.check(not game.scriptError and p.vars[0x4032]==548 and p.flags[0x97c]
          and p.vars[0x40a2]==1 and p.y==11,game.scriptError or "castle revealed")
      end
      field:clearAnimation()
    end
    for _,row in ipairs({{264,1,0x40a5},{265,0,0x40a6,16,15,"right"},
        {269,0,0x40d4,4,13,"up"},{273,0,0x40d5},{277,0,0x40dc,24,9,"up"},{278,0,0x40b6,16,47,"up"}}) do
      local game=prepare()
      local p=game.player
      p.vars[0x40a2]=1
      local target=assert(field:warp(p,row[1],row[2]))
      game:event(Story.warp,target)
      advance(game)
      if row[4] then
        p.x,p.y,p.dir=row[4],row[5],row[6]
        assert(Story.step(game))
        advance(game)
      end
      T.check(not game.scriptError and p.vars[row[3]]==1,game.scriptError or "castle event "..row[1])
      field:clearAnimation()
    end
    -- Member 292 e1 is the Center's route back after the last battle.
    for _,answer in ipairs({false,true}) do
      local game=prepare()
      local p=game.player
      p.map,p.x,p.y,p.dir="zone:146",4,15,"up"
      p.vars[0x40b6],p.vars[0x40a2],p.vars[0x40a1]=5,2,1
      game:event(Story.talk,"actor",4,14)
      game:finish(answer)
      T.check(not game.scriptError and p.vars[0x40b6]==5,game.scriptError or "rematch phase retained")
      if answer then
        T.check(p.map=="zone:272" and p.x==9 and p.y==8 and p.dir=="down"
          and table.concat(game.lines,",")=="151.0,151.1","accept castle transfer")
      else
        T.check(p.map=="zone:146" and p.x==4 and p.y==15
          and table.concat(game.lines,",")=="151.0,151.2","decline castle transfer")
      end
      field:clearAnimation()
    end
    -- Fail each presentation independently, including after the item
    -- has been consumed. Re-entering must still have the original item.
    for _,failure in ipairs({11,9,false}) do
      local game=prepare()
      local p=game.player
      p.map,p.x,p.y,p.dir="zone:278",16,43,"up"
      p.vars[0x40b6],p.inventory[616],p.boxes=1,1,{}
      game:event(function() assert(Script.enter(game,field:zone(p.map))) end)
      advance(game)
      p.y=42
      assert(Story.step(game))
      local stages={}
      advance(game,function(g)
        local demo=g.castleDemo
        local phase=demo and demo.id or field.castleEffect and field.castleEffect.phase
        if phase and stages[#stages]~=phase then stages[#stages+1]=phase end
        if demo and demo.id==failure then demo.error="demo interrupted" end
      end)
      T.check(not game.castleDemo and not field.castleEffect and not game.duration,"presentations released")
      if failure then
        T.check(game.scriptError and game.scriptError:find("demo interrupted",1,true)
          and p.vars[0x40b6]==1 and not p.vars[0x4034] and not p.fieldSettings and p.inventory[616]==1
          and p.flags[660] and p.flags[661] and p.y==43,"rollback scene "..failure)
      else
        T.check(not game.scriptError and table.concat(stages,",")=="11,awaken,9"
          and p.vars[0x4034]==0x1209 and p.vars[0x40b6]==2 and not p.inventory[616]
          and not p.flags[660] and not p.flags[661] and p.y==40,game.scriptError or "awakening order")
        T.eq(field:objectAt(p,16,39).script,8,"encounter actor revealed")
        -- Stop before the final fight. Battle mechanics and the ending
        -- have their own tests. Here we exercise the script handoffs.
        local battles={}
        function game.battle:label(mon) return tostring(mon.id) end
        function game:fight(kind,opts)
          local id=opts.species or opts.trainerId
          battles[#battles+1]=id.."@"..p.vars[0x40b6]
          if kind=="wild" then
            p.party[2]={id=id,level=opts.level}
            return "caught"
          end
          if id==587 then return "win" end
          error("stop before final battle")
        end
        game:event(Story.talk,"actor",16,39)
        advance(game)
        T.eq(table.concat(battles,","),"643@2,587@3,232@5","encounter and trainer order")
        T.check(game.scriptError and game.scriptError:find("stop before final battle",1,true)
          and p.vars[0x40b6]==2 and #p.party==1 and p.party[1].id==495 and p.y==40,
          game.scriptError or "encounter rollback")
      end
      field:clearAnimation()
    end
  end
  local n,total,missing=0,0,{}
  for op,fn in pairs(original) do
    Commands[op]=fn
    total=total+1
    if visited[op] then n=n+1 else missing[#missing+1]=("%04X"):format(op) end
  end
  table.sort(missing)
  print(("Player event command IDs exercised: %d / %d handlers"):format(n,total))
  if #missing>0 then print("Unexercised handler IDs: "..table.concat(missing,", ")) end
end
T.finish()
