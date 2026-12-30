package.path="./?.lua;./?/init.lua;"..package.path
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then print("[skip] HeartGold battle hooks (set HEARTGOLD_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("heartgold")
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love.filesystem.write("mods/fight/manifest.json",[[{"id":"fight","name":"Fight","version":"1.0",
  "api":3,"games":["heartgold"],"entry":"main.lua"}]])
love.filesystem.write("mods/fight/main.lua",[[
  local mod=...
  local out=mod.exports
  out.force={}
  for _,name in ipairs({"battle.exp_award","battle.catch_exp","battle.low_health_alarm","battle.menu_auxiliary",
      "battle.bottom_ui_visible","battle.status_hud_visible","battle.caught_marker_visible","battle.overlay",
      "battle.move_grid_navigation","battle.charge_required","battle.enemy_switch_or_item","battle.style",
      "battle.field_residual","battle.damage","battle.accuracy","battle.turn_order","catch.rate"}) do
    mod.hooks:wrap(name,function(nextLink,...)
      if out.force[name] then return out.force[name](nextLink,...) end
      return nextLink(...)
    end)
  end
]])
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game,p=r.game,r.p
require("src.mods.DSHost").start(game,"heartgold")
local force=assert(game.mods and game.mods.exports.fight).force
local Battle=require("src.core.game4.battle.Battle")
local Roster=require("src.core.game4.battle.Roster")
local Identity=require("src.core.game4.Identity")
local Animation=require("src.core.game4.battle.Animation")

local function record(species,level,extra)
  local mon={species=species,level=level,moves={33},pid=0,friendship=100,pp={},ot=p.name,otId=p.trainerId}
  for k,v in pairs(extra or {}) do mon[k]=v end
  Identity.prepare(cart,mon)
  Roster.store(mon,Roster.mon(cart,mon))
  return mon
end
local b,said
local function settle(battle)
  for _=1,600 do
    if battle.phase=="choose" and not battle.asking or battle.result or battle.panel or battle.menu=="options" and battle.phase=="choose" then return end
    battle:update(1)
  end
end
local function begin(battle)
  b,said=battle,{}
  battle.game,game.battle=game,battle
  local display=battle._display
  battle._display=function(self,text,...) said[#said+1]=text return display(self,text,...) end
  settle(battle)
  said={}
  return battle
end
local function wild(species,level) return begin(Battle.new(cart,p,species,level)) end
local function turn()
  b:_choose()
  b:keypressed("z") b:keypressed("z") b:keypressed("z")
  b:update(1)
  settle(b)
end
local function heard(text)
  for _,line in ipairs(said) do if tostring(line):find(text,1,true) then return true end end
  return false
end
local power={7,1}
force["battle.accuracy"]=function() return true end
force["battle.turn_order"]=function() return true end
force["battle.damage"]=function(_,ctx) return ctx.user.species=="SNORLAX" and power[1] or power[2],{crit=false,typeMult=10} end

p.party={record(143,40),record(143,40)}
wild(16,20)
local ctx
force["battle.field_residual"]=function(_,seen)
  ctx=seen
  return {{side="enemy",amount=5,message="a probe hurts"},{side="player",amount=2.5},{side="enemy",amount=-1}}
end
local foe,mine=b.foe.hp,b.ally.hp
turn()
T.eq(foe-b.foe.hp,12,"battle.field_residual hurts the foe after the hit")
T.eq(mine-b.ally.hp,1,"and refuses part of a point")
T.check(heard("a probe hurts"),"its message is said")
T.eq(ctx and ctx.battlers.player.name,b.ally.name,"both sides are described")
T.same(ctx and ctx.battlers.enemy.types,{"NORMAL","FLYING"},"with their types")
force["battle.field_residual"]=nil

local asked
force["battle.menu_auxiliary"]=function(_,g,info) asked=info.kind return g==game end
b:_choose()
b:keypressed("escape")
T.eq(asked,"wild","battle.menu_auxiliary gets the kind")
force["battle.menu_auxiliary"]=nil

p.party={record(143,40,{moves={33,45,39,55}})}
wild(16,20)
b:keypressed("z") b:keypressed("z")
T.eq(b.menu,"moves","the moves are open")
b.cursor=1
b:keypressed("down")
T.eq(b.cursor,3,"the moves are a grid")
b.cursor=1
force["battle.move_grid_navigation"]=function() return false end
b:keypressed("down")
T.eq(b.cursor,2,"battle.move_grid_navigation makes them a list")
b.cursor=4
b:keypressed("down")
T.eq(b.cursor,5,"with Cancel at its end")
b:keypressed("up")
T.eq(b.cursor,4,"and back")
force["battle.move_grid_navigation"]=nil

p.party={record(143,40,{moves={76}})}
wild(16,20)
foe=b.foe.hp
turn()
T.eq(b.foe.hp,foe,"Solar Beam takes a turn to charge")
local charging
force["battle.charge_required"]=function(_,seen) charging=seen return false end
wild(16,20)
foe=b.foe.hp
turn()
T.eq(foe-b.foe.hp,7,"battle.charge_required skips it")
T.eq(b.ally.volatile.rolling,nil,"and the turn after is free")
T.eq(charging and charging.move.id,"SOLARBEAM","for this move")
T.eq(charging and charging.isCalled,false,"which nothing called")
force["battle.charge_required"]=nil

p.party={record(143,40),record(143,40)}
local one,two=p.party[1],p.party[2]
local seen
force["battle.exp_award"]=function(_,info)
  seen=info
  info.applyShare(info.battle.player.party[2],1,true)
end
power[1]=999
wild(16,5)
local first,other=one.experience,two.experience
turn()
T.eq(one.experience,first,"battle.exp_award gives nothing to who fought")
T.check(two.experience>other,"and all to who did not")
local full=two.experience-other
T.eq(seen and seen.participants,1,"one took part")
T.eq(seen and seen.loser.species,"PIDGEY","against this one")
force["battle.exp_award"]=function(_,info) info.applyShare(info.alive[1],2,false) end
wild(16,5)
first,said=one.experience,{}
turn()
T.eq(one.experience-first,math.floor(full/2),"a split of two is half")
T.check(not heard("EXP"),"a silent share says nothing")
force["battle.exp_award"]=nil

power[1]=7
force["catch.rate"]=function() return true,3 end
local function catch()
  wild(16,5)
  p.inventory["4"]=5
  local before=one.experience
  b:useItem(4)
  settle(b)
  T.eq(b.result,"caught","caught")
  p.party[3]=nil
  return one.experience-before
end
T.eq(catch(),0,"a catch gives no experience")
force["battle.catch_exp"]=function() return true end
T.eq(catch(),full,"battle.catch_exp gives it")
force["battle.catch_exp"]=nil

local Trainer=require("src.core.game4.battle.Trainer")
local trainer
for id=1,200 do
  local ok,fight=pcall(Battle.trainer,cart,p,id)
  if ok and #fight.trainer.party>=2 and not fight.double and fight.foe.species~=92 then trainer=id break end
end
begin(Battle.trainer(cart,p,trainer))
local lead,reserve=b.foe,b.trainer.party[2]
force["battle.enemy_switch_or_item"]=function() return {kind="switch",index=2} end
foe,mine=reserve.hp,b.ally.hp
turn()
T.eq(b.foe,reserve,"battle.enemy_switch_or_item sends another in")
T.eq(foe-reserve.hp,7,"which takes the hit")
T.eq(b.ally.hp,mine,"and does not attack")
T.check(lead.hp>0,"the first is only withdrawn")
force["battle.enemy_switch_or_item"]=function() return {kind="switch",index=7} end
foe,said,power[1]=b.foe,{},1
turn()
power[1]=7
T.check(b.foe==foe and heard(b.foe.name.." used"),"one that does not exist attacks instead")
force["battle.enemy_switch_or_item"]=nil

force["battle.style"]=function() return "set" end
p.settings=p.settings or {1,0,0}
p.settings[3]=0
local function change()
  begin(Battle.trainer(cart,p,trainer))
  power[1]=999
  turn()
  local menu=b.menu
  power[1]=7
  return menu,b.foe
end
local menu=change()
T.check(menu~="options" and b.foe==b.trainer.party[2],"battle.style set does not ask to switch")
force["battle.style"]=function() return "shift" end
p.settings[3]=1
menu=change()
T.eq(menu,"options","and shift asks")
force["battle.style"]=nil

wild(16,5)
local heardOf,stopped
b.animated=true
b.audio={effectPlaying=function() return false end,effect=function() heardOf=(heardOf or 0)+1 end,
  stopEffect=function() stopped=true end}
b.ally.hp=1
local alarm
force["battle.low_health_alarm"]=function(_,info) alarm=info.on end
Animation.alert(b)
T.eq(alarm,true,"battle.low_health_alarm hears of low HP")
T.eq(heardOf,nil,"and silences it")
force["battle.low_health_alarm"]=nil
Animation.alert(b)
T.eq(heardOf,1,"the game's own sounds")
T.eq(stopped,nil,"and goes on")
b.animated=false

local function noop() end
local function image(w,h) return {w=w,h=h,release=noop,setFilter=noop,setPixel=noop,setWrap=noop} end
local old=love
love=setmetatable({image={newImageData=image},graphics=setmetatable({newImage=function(data) return data end,
  newQuad=function(...) return {...} end,getColor=function() return 1,1,1,1 end},
  {__index=function() return noop end})},{__index=old})
p.caught["16"]=true
wild(16,5)
b.animated=false
b:draw()
local pieces,texts,numbers={},0,0
local piece,message,number=b.ui.hpPiece,b.hud.message,b.ui.number
b.ui.number=function(self,...) numbers=numbers+1 return number(self,...) end
b.ui.hpPiece=function(self,id,...) pieces[id]=true return piece(self,id,...) end
b.hud.message=function(self,...) texts=texts+1 return message(self,...) end
local function draw() pieces,texts,numbers={},0,0 b:draw() end
draw()
T.eq(pieces[59],true,"a caught kind has its Ball")
T.eq(texts,1,"the message is drawn")
force["battle.caught_marker_visible"]=function() return nil end
draw()
T.eq(pieces[59],nil,"battle.caught_marker_visible hides it")
T.check(numbers>0,"but not the panels")
force["battle.caught_marker_visible"]=nil
force["battle.status_hud_visible"]=function() return false end
draw()
T.eq(numbers,0,"battle.status_hud_visible hides the panels")
T.eq(texts,1,"but not the message")
force["battle.status_hud_visible"]=nil
force["battle.bottom_ui_visible"]=function() return false end
draw()
T.eq(texts,0,"battle.bottom_ui_visible hides the message")
T.check(numbers>0,"but not the panels")
force["battle.bottom_ui_visible"]=nil
local over=0
force["battle.overlay"]=function(_,state) if state==b then over=over+1 end end
draw()
T.eq(over,1,"battle.overlay draws once a frame")
love=old
game.battle=nil
require("src.mods.Loader").endSession()
T.finish("HeartGold battle hooks")
