package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod hooks skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
local Evolves=require("src.core.game5.Progression")
local Version=require("src.core.GameVersion")
Version.set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Hooks","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.force,out.seen={}, {}
  for _,name in ipairs({"battle.started","battle.turn_started","battle.turn_ended","battle.move_used",
      "battle.damage_dealt","battle.fainted","battle.exp_gained","battle.ball_thrown","pokemon.caught",
      "pokemon.level_up","battle.ended"}) do
    mod.events:on(name,function(ev) out.seen[#out.seen+1]=name out[name]=ev end)
  end
  for _,name in ipairs({"battle.damage","battle.accuracy","battle.turn_order","battle.enemy_action",
      "battle.run","catch.rate","exp.gain","trainer.party","evolution.check"}) do
    mod.hooks:wrap(name,function(nextLink,...)
      if out.force[name] then return out.force[name](nextLink,...) end
      return nextLink(...)
    end)
  end
]])
local b=require("src.core.game5.Battle").new(cart)
local player=require("src.core.game5.Profile").new()
local game={cart=cart,battle=b,text=b.data.text,player=player,background="field",
  field={zone=function() return {id=391} end}}
b.game,b.data.game=game,game
DSHost.start(game,"black")
DSHost.ready(game)
local probe=assert(game.mods and game.mods.exports.probe)
Lifecycle.enter(game,true)
local force=probe.force
local function start(kind,options)
  for i=#probe.seen,1,-1 do probe.seen[i]=nil end
  b:heal(player)
  assert(b:begin(player,kind,options))
  Lifecycle.battleStarted(game)
  for _=1,60 do if b.mode~="message" then break end b:press("start") end
end
local function finish(fn,...)
  local thread=coroutine.create(fn)
  local ok,result=coroutine.resume(thread,...)
  while ok and coroutine.status(thread)~="dead" do ok,result=coroutine.resume(thread) end
  return assert(ok,result) and result
end
local function turn()
  b:press("a") b:press("a")
  for _=1,80 do if b.mode~="message" then break end b:press("start") Lifecycle.battleChanged(game) end
  Lifecycle.battleChanged(game)
end
local hero=b:mon(501,30,31)
hero.moves={{id=33,pp=35}}
player.party={hero}

start("wild",{species=504,level=20})
b.foe.moves={{id=33,pp=35}}
T.eq(probe["battle.started"].species,"PATRAT","battle.started names the wild one")
force["battle.damage"]=function(nextLink,ctx)
  local _,info=nextLink(ctx)
  return ctx.user.species=="OSHAWOTT" and 7 or 1,info
end
force["battle.accuracy"]=function() return true end
local order
force["battle.turn_order"]=function(nextLink,...) order=nextLink(...) return false end
local before,mine=b.foe.hp,hero.hp
turn()
T.eq(before-b.foe.hp,7,"battle.damage decides the damage")
T.check(type(order)=="boolean","battle.turn_order asks the game first")
T.eq(probe["battle.damage_dealt"] and probe["battle.damage_dealt"].damage,7,"battle.damage_dealt reports the last hit")
T.eq(probe["battle.turn_started"].playerAction.id,"TACKLE","battle.turn_started has the chosen move")
T.eq(probe["battle.turn_ended"].turn,1,"battle.turn_ended closes it")
T.check(hero.hp<=mine,"foe answered")
force["battle.accuracy"]=function() return false end
before=b.foe.hp
turn()
T.eq(b.foe.hp,before,"battle.accuracy makes the move miss")

force["battle.run"]=function() return false end
b.hero.ability=nil
T.eq(finish(b.escape,b),false,"battle.run decides the escape")
force["battle.run"]=function() return true end
T.eq(finish(b.escape,b),true,"and allows it")

start("wild",{species=504,level=5})
force["battle.accuracy"]=function() return true end
force["battle.damage"]=function(_,ctx) return ctx.user.species=="OSHAWOTT" and 999 or 1,{crit=false,typeMult=10} end
force["battle.turn_order"]=function() return true end
force["exp.gain"]=function() return 4000 end
local from=hero.level
turn()
T.check(probe["battle.fainted"] and probe["battle.fainted"].species=="PATRAT","battle.fainted names the loser")
local gained=probe["battle.exp_gained"]
T.eq(gained and gained.gained,4000,"exp.gain decides the experience")
T.eq(#gained.levels,hero.level-from,"battle.exp_gained lists each level")
T.check(hero.level>from and probe["pokemon.level_up"].level==hero.level,"pokemon.level_up reaches the last level")

start("wild",{species=504,level=5})
player.balls=5
force["catch.rate"]=function() return false,1 end
b.ballId=4
finish(b.throwBall,b)
T.eq(probe["battle.ball_thrown"].shakes,1,"catch.rate decides the shakes")
force["catch.rate"]=function() return true,3 end
b.ballId=4
T.eq(finish(b.throwBall,b),true,"catch.rate decides the catch")
T.eq(probe["pokemon.caught"].species,"PATRAT","pokemon.caught names it")
T.eq(probe["pokemon.caught"].destination,"party","and where it went")
player.party[2]=nil

force["trainer.party"]=function(nextLink,class,id,party)
  local list=nextLink(class,id,party)
  list[1].level=9
  return list
end
start("trainer",{trainerId=1})
T.eq(b.foe.level,9,"trainer.party changes the team")
Lifecycle.close(game)
require("src.mods.Loader").endSession()
T.finish("black mod hooks")
