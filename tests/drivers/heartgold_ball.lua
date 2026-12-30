-- Pictures of every Poké Ball throw: an opposing trainer, the player, a
-- later Pokémon on each side, and a catch. Use a fresh, imported test identity.
--   HG_BALL_OUT=/out hg-driver tests/drivers/heartgold_ball.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_BALL_OUT"),"set HG_BALL_OUT")
  local Animation=require("src.core.game4.battle.Animation")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Trainer=require("src.core.game4.battle.Trainer")
  game.strict,game.title=true,nil
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=33,665,404,"up"
  p.starter=155
  p.party={{species=155,level=20,moves={33,52},isStarter=true},{species=16,level=20,moves={33,16}}}
  p.inventory=p.inventory or {}
  p.inventory["4"]=5
  Roster.prepare(game.cart,p)
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  game.followerVisible=function() return false end -- the first partner uses its Ball too
  local function picture(name)
    game:draw()
    local image=game.canvas:newImageData()
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    image:release()
  end
  local function film(name,b,kind)
    local steps=0
    while not (b.anim and b.anim.kind==kind and b.anim.frame>=0) do
      game:step(1/60)
      steps=steps+1
      assert(steps<4000,"no "..kind.." for "..name)
    end
    local a,shot=b.anim,0
    while b.anim==a do
      picture(("%s-%03d"):format(name,shot))
      shot=shot+1
      game:step(1/60)
      game:step(1/60)
    end
    assert(shot>20,name.." was too short")
    print("BALL",name,shot)
  end
  local function choose(b)
    for _=1,4000 do
      if b.phase=="choose" and b.menu~="field" then return end
      if b.phase=="choose" then game:action("z") end
      game:step(1/60)
    end
    error("no command prompt")
  end
  local id
  for i=1,60 do
    local t=Trainer.load(game.cart,p,i)
    if not t.double and #t.party>=2 then id=i; break end
  end
  game:challenge("trainer",assert(id),function() end)
  local b=game.battle
  film("1-foe",b,"send")
  film("2-ally",b,"send")
  choose(b)
  b.menu="field" -- show the battle, not the commands
  Animation.send(b,b.foe)
  film("3-foe-later",b,"send")
  b.menu="field"
  Animation.recall(b)
  film("7-recall",b,"recall")
  Animation.send(b,b.ally)
  film("4-ally-later",b,"send")
  game.battle=nil
  game:startBattle(74,3,function() end)
  b=game.battle
  choose(b)
  b.random=function(n) return n==65536 and 1 or math.max(1,math.floor(n*.4)) end
  assert(b:useItem(4))
  film("5-catch",b,"capture")
  picture("6-caught")
  love.event.quit(0)
end
