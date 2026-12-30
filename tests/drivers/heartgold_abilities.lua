-- Pictures of abilities and held items: one after every message and in the
-- middle of every animation. Run in an isolated heartgold-test-* identity;
-- HEARTGOLD_BATTLE_FRAMES is a folder.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_abilities must run in a heartgold-test-* profile")
  local Holding=require("src.core.game4.battle.Holding")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Rules=require("src.core.game4.battle.Rules")
  local folder=os.getenv("HEARTGOLD_BATTLE_FRAMES")
  game.strict,game.title=true,nil
  game.options.dualScreen=false
  game:applyOptions()
  local scene,count
  local function picture()
    count=count+1
    game:draw()
    if not folder or folder=="" then return end
    local data=game.canvas:newImageData()
    local f=assert(io.open(("%s/%s-%02d.png"):format(folder,scene,count),"wb"))
    f:write(data:encode("png"):getString())
    f:close()
    data:release()
  end
  local function run(b)
    local said,clip,taken
    for i=1,20000 do
      if game.battle~=b or b.phase=="choose" and not b.resume and not b.anim then return end
      if b.printer and b.printer.done and b.printer~=said then said=b.printer picture() end
      local a=b.anim
      if a~=clip then clip,taken=a,false end
      if a and a.kind=="move" and not taken and a.frame>=(a.length or 0)/2 then taken=true picture() end
      game:update(1/60)
      if i%6==0 then game:draw() end
      if i%30==0 and not b.anim then game:keypressed("z") game:keyreleased("z") end
    end
    error(scene.." did not end")
  end
  -- mine and theirs are {species=,ability=,item=,moves=}. ready(b) comes
  -- before the first turn, which act(b) starts.
  local function play(name,mine,theirs,ready,act)
    scene,count=name,0
    local p=Profile.new(0,"Ethan")
    Profile.prepare(p)
    p.map,p.x,p.z,p.dir,p.starter=38,363,420,"up",155 -- Route 34
    p.party={{species=mine.species or 155,level=30,moves=mine.moves or {33},pid=0,ability=mine.ability,item=mine.item,
      ot="Ethan",otId=p.trainerId}}
    Roster.prepare(game.cart,p)
    game.player=p
    game:place()
    game.fade,game.areaTimer=nil,0
    if game.events then game.events.thread=nil end
    if theirs.trainer then game:challenge("trainer",theirs.trainer,function() end)
    else game:startBattle(theirs.species or 143,30) end
    local b=assert(game.battle,"no battle")
    b.random=function(n) return (n==100 or n==5) and 1 or n end
    if not theirs.trainer then
      b.foe.ability=theirs.ability or 0
      Holding.give(game.cart,nil,b.foe,theirs.item)
      b.foe.moves={Rules.move(game.cart,150,b.foe.pp)}
    end
    run(b)
    if ready then ready(b) end
    if act then act(b) else b:_act(b.ally.moves[1]) end
    run(b)
    print("abilities: "..scene.." "..count)
    game.battle=nil
  end
  play("intimidate",{species=59,ability=22},{ability=36})
  play("weather",{ability=70},{ability=46,item=234},function(b) b.foe.hp=40 end)
  play("berry",{moves={52}},{species=1,item=184})
  play("custap",{item=210},{ability=24},function(b) b.ally.hp,b.ally.speed=10,1 end)
  play("claw",{item=217},{},function(b) b.ally.speed=1 end)
  play("choice",{item=220,moves={33,52}},{},nil,function(b)
    b:_act(b.ally.moves[1])
    run(b)
    b.menu,b.cursor="moves",2
    b:_select()
    picture()
    b.blockedNotice=nil
    b:_act(b.ally.moves[1])
  end)
  play("trapped",{},{species=202,ability=23},nil,function(b) b:_act() end)
  print("heartgold_abilities: passed")
end
