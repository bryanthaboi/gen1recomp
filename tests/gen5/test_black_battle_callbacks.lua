package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("[skip] Black battle hooks (set BLACK_ROM)") return end
local T=require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/fight/manifest.json",[[{"id":"fight","name":"Fight","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/fight/main.lua",[[
  local mod=...
  local out=mod.exports
  out.force={}
  for _,name in ipairs({"battle.exp_award","battle.catch_exp","battle.low_health_alarm","battle.menu_auxiliary",
      "battle.bottom_ui_visible","battle.status_hud_visible","battle.caught_marker_visible","battle.overlay",
      "battle.move_grid_navigation","battle.charge_required","battle.enemy_switch_or_item",
      "battle.field_residual","battle.damage","battle.accuracy","battle.turn_order","catch.rate"}) do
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
local force=assert(game.mods and game.mods.exports.fight).force
Lifecycle.enter(game,true)
local said={}
local function skip()
  for _=1,120 do
    if b.mode~="message" then return end
    said[#said+1]=tostring(b.message)
    b:press("start")
    Lifecycle.battleChanged(game)
  end
end
local function start(kind,options)
  b:heal(player)
  assert(b:begin(player,kind,options))
  Lifecycle.battleStarted(game)
  skip()
  said={}
end
local function finish(fn,...)
  local thread=coroutine.create(fn)
  local ok,result=coroutine.resume(thread,...)
  while ok and coroutine.status(thread)~="dead" do ok,result=coroutine.resume(thread) end
  return assert(ok,result) and result
end
local function turn() b:press("a") b:press("a") skip() end
local function heard(text)
  for _,line in ipairs(said) do if line:find(text,1,true) then return true end end
  return false
end
local hero,other=b:mon(501,30,31),b:mon(504,30,31)
hero.moves,other.moves={{id=33,pp=35}},{{id=33,pp=35}}
player.party={hero,other}
force["battle.accuracy"]=function() return true end
force["battle.turn_order"]=function() return true end
local power={7,1}
force["battle.damage"]=function(_,ctx) return ctx.user.species=="OSHAWOTT" and power[1] or power[2],{crit=false,typeMult=10} end

start("wild",{species=504,level=20})
b.foe.moves={{id=33,pp=35}}
local ctx
force["battle.field_residual"]=function(_,seen)
  ctx=seen
  return {{side="enemy",amount=5,message="a probe hurts"},{side="player",amount=2.5},{side="enemy",amount=-1}}
end
local foe,mine=b.foe.hp,hero.hp
turn()
T.eq(foe-b.foe.hp,12,"battle.field_residual hurts the foe after the hit")
T.eq(mine-hero.hp,1,"and refuses part of a point")
T.check(heard("a probe hurts"),"its message is said")
T.eq(ctx.battlers.player.name,b:label(hero),"both sides are described")
T.eq(ctx.battlers.enemy.types[1],"NORMAL","with their types")
force["battle.field_residual"]=nil

T.eq(b.mode,"commands","the turn is over")
local asked
force["battle.menu_auxiliary"]=function(_,g,info) asked=info.kind return g==game end
local cursor=b.cursor
b:press("start")
T.eq(asked,"wild","battle.menu_auxiliary gets the kind")
T.eq(b.cursor,cursor,"and takes Start")
force["battle.menu_auxiliary"]=nil

hero.moves={{id=33,pp=35},{id=45,pp=40},{id=39,pp=30},{id=55,pp=25}}
b:press("a")
b:press("down")
T.eq(b.cursor,3,"the moves are a grid")
b:press("up")
force["battle.move_grid_navigation"]=function() return false end
b:press("down")
T.eq(b.cursor,2,"battle.move_grid_navigation makes them a list")
b:press("up") b:press("up")
T.eq(b.cursor,4,"that goes around")
force["battle.move_grid_navigation"]=nil
b:press("b")

hero.moves={{id=76,pp=10}}
start("wild",{species=504,level=20})
turn()
T.eq(b.turn,3,"Solar Beam takes a turn to charge")
local charging
force["battle.charge_required"]=function(_,seen) charging=seen return false end
start("wild",{species=504,level=20})
foe=b.foe.hp
turn()
T.eq(foe-b.foe.hp,7,"battle.charge_required skips it")
T.eq(b.turn,2,"and the turn after is free")
T.eq(charging.move.id,"SOLARBEAM","for this move")
T.eq(charging.isCalled,false,"which nothing called")
force["battle.charge_required"]=nil

hero.moves={{id=33,pp=35}}
local function experience() return hero.exp,other.exp end
local seen
force["battle.exp_award"]=function(_,info)
  seen=info
  info.applyShare(info.battle.game.player.party[2],1,true)
end
power[1]=999
start("wild",{species=504,level=5})
local one,two=experience()
turn()
T.eq(hero.exp,one,"battle.exp_award gives nothing to who fought")
T.check(other.exp>two,"and all to who did not")
T.eq(seen.participants,1,"one took part")
T.eq(seen.loser.species,"PATRAT","against this one")
T.check(heard("gained"),"it is announced")
force["battle.exp_award"]=function(_,info) info.applyShare(info.alive[1],2,false) end
start("wild",{species=504,level=5})
one=hero.exp
turn()
local half=hero.exp-one
T.check(half>0 and not heard("gained"),"a silent share says nothing")
force["battle.exp_award"]=nil
start("wild",{species=504,level=5})
one=hero.exp
turn()
T.check(hero.exp-one>half and hero.exp-one<=2*half+1,"a split of two is about half")

power[1]=7
force["catch.rate"]=function() return true,3 end
local function catch()
  start("wild",{species=504,level=5})
  player.balls,b.ballId=5,4
  one=hero.exp
  T.eq(finish(b.throwBall,b),true,"caught")
  local got=hero.exp-one
  T.eq(player.party[3].exp,b.data:personal(504).exp[5],"the new one gets nothing")
  player.party[3]=nil
  return got
end
T.eq(catch(),0,"a catch gives no experience")
force["battle.catch_exp"]=function() return true end
T.check(catch()>0,"battle.catch_exp gives it")
force["battle.catch_exp"]=nil

local trainer
for id=1,200 do
  local ok,team=pcall(function() return b:begin(player,"trainer",{trainerId=id}) and #b.foes end)
  if ok and team and team>=2 and not b.allies then trainer=id break end
end
start("trainer",{trainerId=trainer})
local first,second=b.foe,b.foes[2]
force["battle.enemy_switch_or_item"]=function() return {kind="switch",index=2} end
foe,mine=second.hp,hero.hp
turn()
T.check(b.foe==second,"battle.enemy_switch_or_item sends another in")
T.eq(foe-second.hp,7,"which takes the hit")
T.eq(hero.hp,mine,"and does not attack")
T.check(first.hp>0 and heard("withdrew"),"the first is withdrawn")
force["battle.enemy_switch_or_item"]=function() return {kind="switch",index=2} end
mine=hero.hp
turn()
T.eq(mine-hero.hp,1,"one that is out already attacks instead")
force["battle.enemy_switch_or_item"]=function() return {kind="item",item="FULL_RESTORE"} end
mine=hero.hp
turn()
T.eq(mine-hero.hp,1,"an item the trainer lacks is not used")
b.opponent.items={17}
force["battle.enemy_switch_or_item"]=function() return {kind="item",item="POTION"} end
mine,foe=hero.hp,b.foe.hp
turn()
T.eq(hero.hp,mine,"one it has takes the turn")
T.eq(b.opponent.items[1]==17,false,"and is spent")
force["battle.enemy_switch_or_item"]=nil

local plays={}
b.audio={play=function(_,id) plays[#plays+1]=id end,effect=function() end,cry=function() end}
local alarm
force["battle.low_health_alarm"]=function(_,info) alarm=info.on end
hero.hp=math.floor(hero.maxHp/5)+1
power[2]=2
turn()
T.eq(alarm,true,"battle.low_health_alarm hears of low HP")
T.eq(#plays,0,"and silences it")
b.audio=nil

local View=require("src.core.game5.battle.View")
local shown={}
local function noted(name,parts)
  return setmetatable(parts or {},{__index=function(_,key)
    return function() shown[name.."."..key]=(shown[name.."."..key] or 0)+1 return 0 end
  end})
end
local view=setmetatable({art=noted("art"),font=noted("font"),small=noted("small"),effects=noted("effects"),
  controls=noted("controls"),gauge=noted("gauge")},{__index=View})
local old=love.graphics
love.graphics=setmetatable({},{__index=function() return function() end end})
start("wild",{species=504,level=5})
local function draw(screen) shown={} view:draw(b,1,screen) end
draw()
T.eq(shown["gauge.draw"],2,"both panels are drawn")
T.eq(shown["controls.commands"],1,"and the commands")
force["battle.status_hud_visible"]=function() return false end
draw()
T.eq(shown["gauge.draw"],nil,"battle.status_hud_visible hides the panels")
T.eq(shown["controls.commands"],1,"but not the commands")
force["battle.status_hud_visible"]=nil
force["battle.bottom_ui_visible"]=function() return false end
draw()
T.eq(shown["gauge.draw"],2,"battle.bottom_ui_visible keeps the panels")
T.eq(shown["controls.commands"],nil,"and hides the commands")
force["battle.bottom_ui_visible"]=nil
local over=0
force["battle.overlay"]=function(_,state) if state==b then over=over+1 end end
draw() draw(1) draw(2)
T.eq(over,2,"battle.overlay draws once a frame, on the top screen")
force["battle.overlay"]=nil

local Gauge=require("src.core.game5.battle.Gauge")
local tiles={}
local panel=setmetatable({enemy=function() end,player=function() end,bar=function() end,
  font={draw=function() end,width=function() return 0 end},fill=function() end,
  tile=function(_,id) tiles[id]=true end},{__index=Gauge})
player.caught=player.caught or {}
local owned=b.owned
b.owned=function() return true end
panel:draw(b,b.foe,false,false,b.foe.hp,1)
T.eq(tiles[27],true,"a caught kind has its Ball")
force["battle.caught_marker_visible"]=function() return nil end
tiles={}
panel:draw(b,b.foe,false,false,b.foe.hp,1)
T.eq(tiles[27],nil,"battle.caught_marker_visible hides it")
b.owned=owned
love.graphics=old
Lifecycle.close(game)
require("src.mods.Loader").endSession()
T.finish("black battle callbacks")
