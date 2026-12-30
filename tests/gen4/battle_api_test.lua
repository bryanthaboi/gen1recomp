-- What mod.battle shows of a battle, and that a move a mod picks is the same
-- as one the player picks. Real battles on Game4, so it needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold mod battle")
local original=love
love=love or require("tests.love_stub")
local UnifiedBattle=require("src.mods.UnifiedBattle")
local BattleAPI=require(UnifiedBattle.moduleFor(4))

local function refused(label,want,value,why)
  T.check(value==nil and why==want,label.." is refused: "..tostring(why))
end
local empty=UnifiedBattle.new(function() return {} end,4,"heartgold")
refused("a snapshot without a battle","no battle",empty:snapshot())
refused("a move without a battle","no battle",empty:submit({id=1,revision=1,kind="move",slot=1}))
refused("one without a game","no battle",BattleAPI.new(function() end):snapshot())
for want,intent in pairs({["intent must be a plain table"]=false,["intent id must be a positive integer"]={revision=1,kind="back"},
    ["invalid battle revision"]={id=1,kind="back"},["unknown battle intent"]={id=1,revision=1,kind="cheat"},
    ["invalid move slot"]={id=1,revision=1,kind="move",slot=5},["unknown battle intent field"]={id=1,revision=1,kind="back",hp=0},
    ["target must be a battler id 0-3"]={id=1,revision=1,kind="target",target=4}}) do
  refused("a bad intent",want,empty:submit(intent))
end

local rom=os.getenv("HEARTGOLD_ROM")
if rom then
  local file=assert(io.open(rom,"rb"))
  local cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  local Run=require("tests.gen4.support.field_run")
  local route33=require("tests.gen4.support.route33_save")
  local Encoder=require("src.core.SaveSerializer")
  local Identity=require("src.core.game4.Identity")
  local HIKER,TWINS=61,10

  -- An open adventure with two Pokémon, and both ways to get mod.battle.
  local function open(seed)
    math.randomseed(seed)
    require("src.core.game4.Rng").seed(seed)
    local p=route33(0,155)
    p.party[1].item=221
    p.party[2]={species=158,level=18}
    Identity.prepare(cart,p.party[2])
    local run=Run.new(cart,p)
    local game=run.game
    game.challenge=nil -- the real one
    return game,p,UnifiedBattle.new(function() return game end,4,"heartgold"),BattleAPI.new(game)
  end
  -- Lets the battle run until the player is asked something.
  local function wait(game)
    for _=1,6000 do
      local b=game.battle
      if not b or b.phase=="choose" and not b.anim and not (b.printer and not b.printer.done) then return b end
      b:update(0.1)
    end
    error("The battle stalled")
  end
  local function state(game,p)
    local b=game.battle
    local parts={Encoder.encode(p)}
    if b then
      for _,mon in ipairs(b.double and {b.allies[1],b.allies[2],b.foes[1],b.foes[2]} or {b.ally,b.foe}) do
        parts[#parts+1]=Encoder.encode({mon.hp,mon.status or "",mon.pp,mon.stages})
      end
      parts[#parts+1]=table.concat({b.phase,b.menu,b.cursor,b.turns,b.commandSlot or 0,#(b.pendingCommands or {})},"/")
    end
    return table.concat(parts,"\n")
  end

  -- ------- what a snapshot shows
  local game,p,api,old=open(1)
  refused("the field","no battle",api:snapshot())
  local over
  local met=require("src.core.game4.Records").get(p,8)
  game:startBattle(19,20,function(result) over=result end)
  T.eq(require("src.core.game4.Records").get(p,8),met+1,"a wild battle is counted")
  local b=game.battle
  local locked=api:snapshot()
  T.eq(locked.prompt,"locked","while the battle opens nobody can choose")
  refused("a move then","battle menu is covered",api:submit({id=1,revision=locked.revision,kind="menu",choice="fight"}))
  wait(game)
  local snap=api:snapshot()
  T.same({snap.kind,snap.catchable,snap.prompt,snap.turn,snap.double,snap.active,#snap.battlers,#snap.targets,#snap.party},
    {"wild",true,"menu",0,false,0,2,0,2},"a wild battle asks what to do")
  T.check(snap.revision>locked.revision,"with a revision of its own")
  T.same({snap.player.species,snap.player.item,snap.player.level,snap.player.hp,snap.player.maxHp,snap.player.id,snap.player.partyIndex},
    {"CYNDAQUIL","KINGS_ROCK",18,b.ally.hp,b.ally.maxHp,0,1},"the player's Pokémon")
  T.same({snap.enemy.species,snap.enemy.name,snap.enemy.level,snap.enemy.hp,snap.enemy.maxHp,snap.enemy.side,snap.enemy.id},
    {"RATTATA","RATTATA",20,b.foe.hp,b.foe.maxHp,"enemy",1},"and the wild one")
  local moves={}
  for i,move in ipairs(snap.moves) do
    moves[i]=("%d %s %s %d/%d %d %s"):format(move.slot,move.id,move.type,move.pp,move.maxPp,move.power,tostring(move.disabled))
  end
  T.eq(table.concat(moves,", "),"1 LEER NORMAL 30/30 0 false, 2 SMOKESCREEN NORMAL 20/20 0 false, "
    .."3 EMBER FIRE 25/25 40 false, 4 QUICK_ATTACK NORMAL 30/30 40 false","its moves")
  T.same({snap.party[1].active,snap.party[2].active,snap.party[2].species,snap.party[2].slot},{true,false,"TOTODILE",2},"the party")
  T.same({snap.items[1].id,snap.items[1].count,snap.items[1].ball,snap.items[1].catchable},{"POKE_BALL",5,true,true},"the Balls")
  T.check(snap.items[1].catchChance>0 and snap.items[1].catchChance<=100,"with the chance to catch")
  T.check(snap.message[1]:find("CYNDAQUIL",1,true),"and the text: "..snap.message[1])
  local same=old:snapshot()
  same.revision=snap.revision
  T.same(same,snap,"the same for every API version")

  -- Nothing in it is the game's own, and looking rolls nothing.
  local mine,kept={},state(game,p)
  local function collect(value,into,skip)
    if type(value)~="table" or into[value] or skip and skip[value] then return end
    into[value]=true
    for _,inner in pairs(value) do collect(inner,into,skip) end
  end
  collect(b.ally,mine) collect(b.foe,mine) collect(p,mine)
  local shown,shared={},0
  collect(snap,shown)
  for value in pairs(shown) do if mine[value] then shared=shared+1 end end
  T.eq(shared,0,"a snapshot is a copy")
  snap.enemy.hp,snap.player.moves[1].pp,snap.party[1].native.level,snap.enemy.stages.attack=0,0,1,6
  T.eq(state(game,p),kept,"so changing it changes nothing")
  math.randomseed(77)
  require("src.core.game4.Rng").seed(77)
  local roll=math.random()
  math.randomseed(77)
  require("src.core.game4.Rng").seed(77)
  for _=1,3 do snap=api:snapshot() end
  T.eq(math.random(),roll,"and looking uses no luck")

  -- ------- one move
  local id=0
  local function submit(kind,fields,who)
    id=id+1
    local intent={id=id,revision=(who or api):snapshot().revision,kind=kind}
    for k,v in pairs(fields or {}) do intent[k]=v end
    return (who or api):submit(intent)
  end
  local function nothing(label,want,kind,fields)
    local before=state(game,p)
    refused(label,want,submit(kind,fields))
    T.eq(state(game,p),before,label.." changes nothing")
  end
  nothing("a move before Fight","move menu is not active","move",{slot=3})
  nothing("a target before a move","target cursor is not active","target",{target=1})
  nothing("going back from the start","move menu is not active","back")
  nothing("a Safari action","safari is not available on HeartGold yet","safari",{action="ball"})
  T.check(submit("menu",{choice="fight"}) and api:snapshot().prompt=="moves","Fight opens the moves")
  T.check(submit("back") and api:snapshot().prompt=="menu","back closes them")
  local stale=api:snapshot().revision
  T.check(submit("menu",{choice="fight"}),"Fight again")
  refused("what was meant for the menu","stale battle context",api:submit({id=id+1,revision=stale,kind="move",slot=3}))
  local seen=api:snapshot()
  game:action("down")
  refused("a choice after the player moved the cursor","stale battle context",api:submit({id=id+1,revision=seen.revision,kind="move",slot=3}))
  nothing("a second Fight","battle menu is not active","menu",{choice="fight"})
  b.ally.pp["52"]=0
  T.eq(api:snapshot().moves[3].pp,0,"a move can run out")
  nothing("a move without PP","move has no PP","move",{slot=3})
  b.ally.pp["52"]=25
  b.ally.volatile.disabled="52"
  T.eq(api:snapshot().moves[3].disabled,true,"or be disabled")
  nothing("a disabled move","move is disabled","move",{slot=3})
  b.ally.volatile.disabled=nil
  b.ally.moves[4],b.moves[4]=nil,nil
  nothing("a move it doesn't have","invalid move slot","move",{slot=4})

  local foe=b.foe.hp
  T.check(submit("move",{slot=3}),"Ember is accepted")
  refused("the same intent again","replayed intent",api:submit({id=id,revision=api:snapshot().revision,kind="move",slot=3}))
  nothing("another one during the turn","battle menu is covered","move",{slot=3})
  for _=1,12 do
    wait(game)
    if b.turns==1 and b.phase=="choose" then break end
  end
  snap=api:snapshot()
  T.same({snap.turn,b.ally.pp["52"],p.party[1].pp["52"],snap.moves[3].pp},{1,24,24,24},"it takes one PP, in the save too")
  T.check(b.foe.hp<foe and snap.enemy.hp==b.foe.hp,("and %d of the wild Pokémon's %d HP"):format(foe-b.foe.hp,foe))

  -- ------- the party, the Bag and running
  submit("menu",{choice="fight"})
  submit("back")
  local before=state(game,p)
  for choice,ask in pairs({party="party",item="locked"}) do
    local old=api:snapshot().revision
    T.check(submit("menu",{choice=choice}) and b.panel and b.panel.page==(choice=="item" and "bag" or "party"),choice.." opens")
    T.eq(api:snapshot().prompt,ask,"and it is the player's")
    refused("what was meant for the menu","stale battle context",api:submit({id=id+1,revision=old,kind="menu",choice="run"}))
    for _,behind in ipairs({"fight","party","item","run"}) do
      nothing(behind.." behind it","battle menu is covered","menu",{choice=behind})
    end
    nothing("closing it","battle menu is covered","back")
    if choice=="item" then
      game:action("z")
      T.same({b.panel.page,api:snapshot().prompt},{"pocket","locked"},"a pocket is too")
      b.panel.page,b.panel.medicine="party",17
      T.eq(api:snapshot().prompt,"locked","and choosing who gets a Potion")
      b.panel.page,b.panel.medicine="pocket",nil
      game:action("x")
    end
    game:action("x")
    T.check(not b.panel and api:snapshot().prompt=="menu","the player closes it")
    b.cursor=1
    T.eq(state(game,p),before,"and nothing else has changed")
  end
  local ember=b.ally.moves[3]
  b.menu,b.ally.volatile.rolling="field",{turn=1,move=ember}
  for _,choice in ipairs({"party","item","run"}) do
    nothing(choice.." during Rollout","menu choice "..choice.." is not available now","menu",{choice=choice})
  end
  b.ally.volatile.rolling=nil

  submit("menu",{choice="party"})
  for _,key in ipairs({"right","z","z"}) do game:action(key) end
  for _=1,12 do if wait(game).turns==2 and b.phase=="choose" then break end end
  snap=api:snapshot()
  T.same({snap.player.species,snap.player.partyIndex,snap.turn,snap.party[1].active,snap.party[2].active},
    {"TOTODILE",2,2,false,true},"the player switches there, for a turn")
  local tried,kept=b.escapes,b.random
  b.ally.hp,b.ally.speed,b.foe.speed=b.ally.maxHp,10,200
  local pp=Encoder.encode(b.ally.pp)
  b.random=function(n) return n or 0.99 end
  T.check(submit("menu",{choice="run"}),"running from a faster Pokémon")
  for _=1,12 do if wait(game).turns==3 and b.phase=="choose" then break end end
  b.random=kept
  T.same({game.battle==b,b.turns,b.escapes,Encoder.encode(b.ally.pp)},{true,3,tried+1,pp},"can fail and cost the turn")
  T.eq(over,nil,"so the battle goes on")
  -- Without PP only Struggle is left.
  b.ally.hp,b.ally.speed,b.foe.speed=b.ally.maxHp,200,10
  for key in pairs(b.ally.pp) do b.ally.pp[key]=0 end
  b:_choose()
  foe=b.foe.hp
  T.check(submit("menu",{choice="fight"}),"without PP Fight is enough")
  T.check(b.phase~="choose" and b.message:find("has no\nmoves left!",1,true),"it says so and struggles")
  for _=1,12 do if wait(game)~=b or b.turns==4 and b.phase=="choose" then break end end
  T.check(b.foe.hp<foe,"and it does")

  if game.battle~=b or b.phase~="choose" then
    game:startBattle(19,5,function(result) over=result end)
    b=wait(game)
  end
  b.ally.speed,b.foe.speed,over=200,10,nil
  T.check(submit("menu",{choice="run"}),"running from a slower one")
  nothing("Fight on the way out","battle menu is covered","menu",{choice="fight"})
  for _=1,50 do if over then break end game:action("x");if game.battle then game.battle:update(0.1) end end
  T.eq(over,"fled","works")
  game:startBattle(19,5,function() end)
  b=wait(game)
  b.ally.volatile.rolling={turn=1,move=ember}
  T.check(submit("menu",{choice="fight"}) and b.turns==1,"Fight goes on with Rollout")

  local token=game.adopted
  game.adopted=nil
  refused("a battle without its adventure","no battle",api:snapshot())
  game.adopted=token

  -- ------- switching and items, past the game's own screens
  local function turnOver(turn)
    for _=1,40 do
      local at=wait(game)
      if at~=b or at.turns>=turn then return end
      game:action("x")
    end
  end
  game,p,api=open(4)
  p.party[3]={species=175,level=1,egg=true,pid=1,hp=1}
  p.party[4]={species=152,level=18}
  Identity.prepare(cart,p.party[4])
  p.inventory["17"],p.inventory["38"],p.inventory["57"],p.inventory["63"]=2,1,1,1
  game:startBattle(19,3,function(result) over=result end)
  b,id=wait(game),0
  b.foe.maxHp,b.foe.hp,b.foe.speed=500,500,1
  snap=api:snapshot()
  local rows={}
  for _,row in ipairs(snap.items) do
    rows[row.id]=("%d %s %s %s"):format(row.count,tostring(row.ball),tostring(row.needsTarget),tostring(row.needsMove))
  end
  T.same({rows.POKE_BALL,rows.POTION,rows.ETHER,rows.X_ATTACK,rows.POKE_DOLL},
    {"5 true false false","2 false true false","1 false true true","1 false false false","1 false false false"},"the items of a battle")
  local why={}
  for i,row in ipairs(snap.party) do why[i]=row.switchReason or row.canSwitch end
  T.same(why,{"it is already in battle",true,"it is an Egg",true},"who can come in")
  T.check(snap.canSwitch and snap.canUseItem,"both can be done")
  nothing("the one that is out","it is already in battle","switch",{slot=1})
  nothing("an Egg","it is an Egg","switch",{slot=3})
  nothing("an empty slot","no Pokemon in that slot","switch",{slot=6})
  nothing("a Potion for nobody","that item needs a party slot","item",{item="POTION"})
  nothing("an Ether for no move","that item needs a move slot","item",{item="ETHER",slot=1})
  nothing("an item that isn't there","that item can't be used now","item",{item="MASTER_BALL"})
  nothing("one that doesn't exist","unknown item","item",{item="NOPE"})
  b.ally.volatile.rooted=true
  T.eq(api:snapshot().party[2].switchReason,"the Pokemon in battle can't leave","a rooted one stays")
  nothing("switching it","the Pokemon in battle can't leave","switch",{slot=2})
  b.ally.volatile.rooted=nil
  refused("a Potion at full HP","it won't have any effect",submit("item",{item="POTION",slot=1}))
  T.eq(p.inventory["17"],2,"which is kept")
  local turn=b.turns
  T.check(submit("item",{item="X_ATTACK"}) and not b.panel,"an X Attack")
  turnOver(turn+1)
  T.same({b.turns,b.ally.stages.attack,p.inventory["57"]},{turn+1,1,nil},"works and costs the turn")
  p.party[2].hp=1
  turn=b.turns
  T.check(submit("item",{item="POTION",slot=2}),"a Potion for the bench")
  turnOver(turn+1)
  T.same({b.turns,p.party[2].hp,p.inventory["17"]},{turn+1,21,1},"works too")
  b.ally.pp["52"],p.party[1].pp["52"]=3,3
  turn=b.turns
  T.check(submit("item",{item="ETHER",slot=1,move=3}),"an Ether")
  turnOver(turn+1)
  T.same({b.turns,b.ally.pp["52"],p.inventory["38"]},{turn+1,13,nil},"fills up that move")
  turn=b.turns
  submit("menu",{choice="party"})
  T.check(submit("switch",{slot=2}) and not b.panel,"a switch from the open party")
  turnOver(turn+1)
  T.same({b.turns,b.active,b.ally.species},{turn+1,2,158},"sends it out for a turn")
  b.ally.hp,p.party[2].hp,b.foe.speed=1,1,999
  submit("menu",{choice="fight"})
  submit("move",{slot=1})
  for _=1,60 do
    wait(game)
    if b.menu=="options" or b.panel then break end
    if b.phase=="choose" and b.menu~="options" then
      b.ally.hp,p.party[2].hp=1,1
      submit("menu",{choice="fight"}) submit("move",{slot=1})
    else game:action("x") end
  end
  T.eq(b.options and b.options.first,1217,"after one faints it asks")
  snap=api:snapshot()
  T.same({snap.prompt,snap.canSwitch,snap.canUseItem,snap.party[2].switchReason},{"locked",true,false,"it has fainted"},"and a switch is the answer")
  T.check(submit("switch",{slot=4}),"which goes through")
  T.same({b.active,b.panel},{4},"with that one, and no screen left open")

  game:startBattle(19,3,function(result) over=result end)
  b=wait(game)
  local count=p.inventory["4"]
  T.check(submit("item",{item="POKE_BALL"}),"a Ball")
  T.eq(p.inventory["4"],count-1,"is thrown")
  game:startBattle(19,3,function(result) over=result end)
  b=wait(game)
  T.check(submit("item",{item="POKE_DOLL"}) and b.result=="fled","a Poke Doll gets away")

  game,p,api=open(5)
  p.party[3]={species=152,level=18}
  Identity.prepare(cart,p.party[3])
  p.inventory["17"],p.inventory["63"],id=2,1,0
  game:challenge("trainer",TWINS,function() end)
  b=wait(game)
  snap=api:snapshot()
  for _,row in ipairs(snap.items) do T.check(row.id~="POKE_DOLL","no Poke Doll against a trainer") end
  nothing("a Ball at a trainer","a trainer's Pokemon can't be caught","item",{item="POKE_BALL"})
  T.check(submit("switch",{slot=3}) and b.commandSlot==2,"in a double battle the second one is next")
  T.eq(api:snapshot().party[3].switchReason,"it was already chosen","and that slot is taken")
  nothing("the same one twice","it was already chosen","switch",{slot=3})
  p.party[1].hp=5
  T.check(submit("item",{item="POTION",slot=1}),"while the other gets a Potion")
  turnOver(1)
  T.eq(b.activeSlots[1],3,"and both happen")

  -- ------- a mod plays exactly what the player would
  local function goTo(at,slot)
    for _=1,8 do
      if at.cursor==slot then return end
      local row,want=at.cursor>2,slot>2
      if row~=want then game:action(want and "down" or "up")
      else game:action(slot%2==0 and "right" or "left") end
    end
    error("Slot "..slot.." can't be reached")
  end
  local used,forced=0,0
  local arrows={fight={"up"},party={"up","right"},run={"up","down"},item={"up","down","left"}}
  local order={"party","fight","run","fight","item","fight"}
  -- Plays a whole battle, by keys or as a mod. Returns every turn's state.
  local function play(seed,start,mod)
    local over,log=nil,{}
    game,p,api=open(seed)
    start(function(result) over=result end)
    id,used=0,0
    local asked=0
    for step=1,400 do
      b=wait(game)
      if over or not b then break end
      local ask=api:snapshot().prompt
      if ask=="menu" then
        asked=asked+1
        local choice=order[(asked-1)%#order+1]
        -- Only one wild battle is run from, and a second Pokémon can't.
        if choice=="run" and (not b.trainer and seed~=3 or b.commandSlot==2) then choice="fight" end
        if mod then assert(submit("menu",{choice=choice}))
        else
          if b.menu=="field" then game:action("z") end
          for _,key in ipairs(arrows[choice]) do game:action(key) end
          game:action("z")
        end
      elseif ask=="moves" then
        local slot
        for i=0,3 do
          local at=(step+i)%4+1
          local move=b.moves[at]
          if move and (not move.key or b.ally.pp[move.key]>0) then slot=at;break end
        end
        used=used+1
        if mod then assert(submit("move",{slot=slot})) else goTo(b,slot);game:action("z") end
      elseif ask=="target" then
        local targets=api:snapshot().targets
        local target=targets[step%#targets+1]
        if mod then assert(submit("target",{target=target}))
        else
          -- 1 and 3 are above 2 and 0. A key doesn't lead to a place out of reach.
          local x,y=(target==3 or target==0) and "left" or "right",target%2==1 and "up" or "down"
          for _,key in ipairs({x,y,x}) do if b.cursor~=target+1 then game:action(key) end end
          game:action("z")
        end
      elseif b.panel and not b.panel.forced then game:action("x")
      elseif b.panel then
        if mod then
          forced=forced+1
          for _,choice in ipairs({"party","run"}) do
            local ok,why=submit("menu",{choice=choice})
            assert(not ok and why=="battle menu is covered",why)
          end
        end
        -- The next healthy one. Mods can't answer this yet.
        for index,record in ipairs(p.party) do if record.hp>0 and b:switch(index,true) then break end end
      else game:action("x") end
      log[#log+1]=state(game,p)
    end
    assert(over,"The battle did not end")
    log[#log+1]=over.." "..Encoder.encode(p)..math.random(1,1e6)
    return log
  end
  local results,total={},0
  local function compare(label,seed,start)
    local keys=play(seed,start,false)
    local mods=play(seed,start,true)
    local first
    for i=1,math.max(#keys,#mods) do if keys[i]~=mods[i] then first=first or i end end
    T.check(not first,("%s: the same battle by keys and by a mod (%d choices%s)"):format(label,#keys,
      first and ", different from "..first or ""))
    results[mods[#mods]:match("^%a+")]=true
    total=total+used
  end
  for seed=1,3 do
    compare("wild "..seed,seed,function(done) game:startBattle(({19,41,74})[seed],20,done) end)
    compare("Hiker "..seed,seed,function(done) game:challenge("trainer",HIKER,done) end)
    compare("Twins "..seed,seed,function(done) game:challenge("trainer",TWINS,done) end)
  end
  T.check(total>40 and results.won and results.fled,"enough moves to tell: "..total)
  T.check(forced>0,"and nobody gets out of sending the next one: "..forced)

  game,p,api=open(7)
  game:challenge("trainer",HIKER,function() end)
  id=0
  b=wait(game)
  before=state(game,p)
  T.check(submit("menu",{choice="run"}) and b.phase~="choose","a Trainer's battle answers for itself")
  for _=1,50 do if b.phase=="choose" then break end game:action("x");b:update(0.1) end
  T.same({game.battle==b,b.turns,state(game,p)==before},{true,0,true},"nobody runs from it, and it costs no turn")

  -- ------- two at once
  game,p,api=open(5)
  game:challenge("trainer",TWINS,function() end)
  id=0
  b=wait(game)
  T.check(b.double,"the Twins battle together")
  for _,foe in ipairs(b.foes) do foe.hp,foe.maxHp=200,200 end
  snap=api:snapshot()
  T.same({snap.kind,snap.catchable,snap.double,snap.active,#snap.battlers},{"trainer",false,true,0,4},"four Pokémon")
  local sides={}
  for i,row in ipairs(snap.battlers) do sides[i]=row.id..row.side..row.partyIndex..row.species end
  T.eq(table.concat(sides," "),("0player1CYNDAQUIL 1enemy1%s 2player2TOTODILE 3enemy2%s"):format(
    snap.battlers[2].species,snap.battlers[4].species),"in their places")
  T.eq(snap.battlers[4].hp,b.foes[2].hp,"with their own HP")
  submit("menu",{choice="fight"})
  T.eq(#api:snapshot().targets,0,"no targets before a move")
  T.check(submit("move",{slot=4}),"Quick Attack")
  snap=api:snapshot()
  T.same({snap.prompt,snap.targets},{"target",{1,2,3}},"asks for a target, and the partner is one")
  nothing("itself","that move cannot target that battler","target",{target=0})
  T.check(submit("back") and api:snapshot().prompt=="moves" and submit("move",{slot=4}),"the player can change their mind")
  local first,second=b.foes[1].hp,b.foes[2].hp
  T.check(submit("target",{target=3}),"the second Twin's Pokémon")
  snap=api:snapshot()
  T.same({snap.prompt,snap.active,snap.player.species,snap.turn,b.foes[2].hp},{"menu",2,"TOTODILE",0,second},
    "then the partner is asked, and nothing has happened yet")
  nothing("running as the second","menu choice run is not available now","menu",{choice="run"})
  T.check(submit("menu",{choice="party"}) and b.panel,"it can look at the party")
  game:action("x")
  submit("menu",{choice="fight"})
  local at
  for _,move in ipairs(api:snapshot().moves) do if move.power>0 then at=at or move.slot end end
  submit("move",{slot=at})
  T.check(submit("target",{target=3}),"both choose the same one")
  for _=1,200 do
    if b.turns==1 and b.phase=="choose" or game.battle~=b then break end
    b:update(0.1)
  end
  T.check(b.foes[2].hp<second and b.foes[1].hp==first,"and only that one is hurt")
  T.eq(p.party[1].pp["98"],29,"for one PP")
  b.foes[1].hp=0
  snap=api:snapshot()
  T.same({snap.battlers[2].absent,snap.battlers[2].active,snap.battlers[4].absent},{true,false,false},"one that fainted is absent")
  b.allies[1].hp=0
  b:_choose(2)
  wait(game)
  T.check(submit("menu",{choice="run"}) and b.phase~="choose","and alone, the second can ask to run")

  -- ------- the catching lesson plays itself
  game,p,api=open(6)
  game:challenge("tutorial",nil,function() end)
  wait(game)
  snap=api:snapshot()
  T.same({snap.kind,snap.prompt,snap.catchable},{"oldman","locked",false},"nobody chooses in the lesson")
  id=0
  nothing("a mod there","battle kind is not controllable","menu",{choice="fight"})
end
love=original
T.finish()
