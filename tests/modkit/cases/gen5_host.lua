-- Black host, mod loader and persistence. No cartridge or device needed.
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.modkit")
T.sdk.captureRuntime()
local Version=require("src.core.GameVersion")
local previous=Version.get()
Version.set("black")
local fs=love.filesystem
local oldAudio=love.audio
love.audio=nil
local Game=require("src.core.Game5")
local Field=require("src.core.game5.Field")
local Font=require("src.core.game5.Font")
local Session=require("src.core.SessionLifecycle")
local Loader=require("src.mods.Loader")
local Lifecycle=require("src.core.game5.Lifecycle")
local Serializer=require("src.core.SaveSerializer")
local Cart=require("src.import.gen5.Cart")
local icons=require("src.mods.gen5.Content").icons
for _,edition in ipairs({"black","white"}) do
  local ctx={game={cart=Cart.new(nil,edition)},id=function() return "PIKACHU" end}
  T.eq(icons.read(ctx,25),edition.."/icons/PIKACHU","icon path follows the imported "..edition.." cartridge")
end
local field,font=Field.new,Font.new
Field.new=function()
  return {boardData={days={}},mapName=function(_,id) return id end,
    zone=function(_,map) return {id=map=="bedroom" and 391 or 392} end,
    tile=function() return "floor" end,clearAnimation=function() end}
end
Font.new=function() return {} end

local function boot()
  local g=Game.new()
  g:load()
  g.text={get=function(_,bank,id) return "Test"..id end}
  return g
end
local function close(g)
  Session.endGameSession(g)
  Loader.endSession()
end

local vanilla=boot()
T.eq(vanilla.mods,nil,"ordinary play has no loader")
vanilla:scene("field")
T.eq(vanilla.player.modData,nil,"ordinary play adds no mod buckets")
close(vanilla)

fs.write("mods/probe/manifest.json",[[{"id":"probe","name":"Black probe","version":"2.0.0",
  "entry":"main.lua","api":3,"games":["black"]}]])
fs.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.log={}
  out.world=function() return mod.world:current() end
  out.party=function() return mod.world:party() end
  out.read=function() return mod.battle:snapshot() end
  out.supports=function(name) return mod:supports("world",name) end
  out.block=function() return mod.world:replaceBlock(1,1,1) end
  out.warp=function() return mod.world:warpTo("ZONE_1",1,1) end
  out.context=function() return mod.storage:context(mod.game) end
  out.set=function(n) mod.save:set("counter",n) end
  out.get=function() return mod.save:get("counter") end
  out.set(3)
  mod.events:on("flag.changed",function(ev) out.flag=ev end)
  mod.events:on("save.loading",function(ev) out.loading=(out.loading or 0)+1 end)
  mod.hooks:wrap("save.write",function(next,game) if out.veto then return false end return next(game) end)
  mod.hooks:wrap("input.step",function(next,game,dt)
    out.dt=dt
    if out.tap then mod.input:tap(game,"a") out.tap=nil end
    return next(game,dt)
  end)
  mod.hooks:wrap("core.logic_speed",function(next,game)
    return next(game)*(out.speed or 1)
  end)
  mod.hooks:wrap("render.hud",function(next,game,view)
    out.view=view
    return next(game,view)
  end)
  mod.migrations:add("2.0.0",function(bucket,draft)
    bucket.counter=bucket.counter+1
    if out.bad then draft.meta.playthroughId="wrong" end
  end)
  for _,event in ipairs({"game.ready","map.entered","map.exited","world.stepped",
        "battle.started","battle.turn_started","battle.ended","session.ending",
        "save.created","save.loaded","save.writing"}) do
    mod.events:on(event,function(ev)
      out.log[#out.log+1]=event
      if event=="game.ready" then out.ready=ev.game==mod.game end
      if event=="battle.ended" then out.result=ev.result end
      if event=="map.exited" then out.destination=ev.toMapId end
      if event=="world.stepped" then out.landing=ev.x end
      if event=="save.created" then out.id=out.context().playthroughId end
      if event=="save.writing" then ev.meta.playthroughId="wrong" end
      if event=="battle.started" then out.foe=out.read().enemy.speciesId end
      if event=="map.entered" then out.zone,out.from,out.via=out.world().zone,ev.fromMapId,ev.via end
    end)
  end
]])
local g=boot()
local probe=assert(g.mods.exports.probe)
T.check(probe.ready,"mod.game receives game.ready")
T.check(probe.supports("current") and probe.supports("party"),"world reads available")
T.check(probe.supports("warpTo"),"warps are advertised")
T.eq(probe.warp(),nil,"no warp at title")
T.check(not probe.supports("replaceBlock"),"no block edits")
local ok,why=probe.block()
T.check(not ok and why:find("Black"),"unsupported operations explain why")
T.eq(probe.party(),nil,"no party at title")
T.eq(probe.world(),nil,"no world at title")
T.eq(probe.context(),nil,"no storage at title")
T.eq(probe.read(),nil,"no battle at title")
g.player.name,g.fresh="Test",true
g:scene("field")
g:scene("field")
T.same(probe.log,{"game.ready","save.created","map.entered"},"one adoption and map entry")
T.eq(probe.zone,391,"map visible during announcement")
T.eq(probe.via,"boot","initial field entry")
T.eq(#probe.party(),0,"empty party before starter")
local ds=require("src.mods.DSHost")
local prefs=require("src.core.game4.Preferences")
probe.speed=2
g.speedOverride=1
T.eq(g:logicSpeed(),2,"speed hook")
probe.speed=1
probe.tap=true
ds.step(g,1/60)
g.input:step()
T.check(g.input:wasPressed("a") and probe.dt==1/60,"mod input in the active sample")
g.input:step()
ds.hud(g,prefs.hudViewport)
T.same(probe.view,prefs.hudViewport(g),"HUD uses the primary display bounds")
local id=assert(probe.id)
probe.set(8)
g:quickSave()
T.eq(g.hint,"Game saved","profile saved")
T.eq(g.player.meta.playthroughId,id,"callback cannot replace save identity")
local path="saves/black/slot1.lua"
local body=assert(fs.read(path))
probe.set(20)
g:quickLoad()
T.eq(probe.get(),8,"reload discards unsaved bucket edits")
T.eq(probe.context().playthroughId,id,"same identity on reload")
T.same(probe.log,{"game.ready","save.created","map.entered","save.writing",
  "save.loaded","map.entered"},"save before load and one entry on reload")

local old=Serializer.decode(body)
old.meta.mods[1].version="1.0.0"
fs.write(path,Serializer.encode(old))
probe.bad=true
g:quickLoad()
T.eq(probe.get(),8,"invalid migration rejected")
g:quickSave()
T.eq(g.player.meta.mods[1].version,"1.0.0","failed migration retries")
probe.bad=false
g:quickLoad()
T.eq(probe.get(),9,"accepted migration applied")
g:quickSave()
T.eq(g.player.meta.mods[1].version,"2.0.0","successful migration recorded")
local saved=assert(fs.read(path))
probe.log={}
g:walk("right")
T.eq(#probe.log,0,"motion is pending")
local steps=0
while g.motion do steps=steps+1 g:update(1/60) end
T.eq(steps,16,"sixteen frames for a step")
for _=1,20 do g:update(1/60) end
g:place{map="home",x=3,y=2,dir="up"}
T.same(probe.log,{"world.stepped","map.exited","map.entered"},"land once then change zones")
T.eq(probe.world().mapId,"ZONE_392","destination")
T.eq(probe.from,"ZONE_391","source zone")
T.eq(probe.destination,"ZONE_392","exit reports destination")
T.eq(probe.landing,6,"step reports landing tile")
local position=probe.world()
position.block.tileSize,position.x=0,0
T.check(probe.world().x==3 and probe.world().block.tileSize==16,"detached field snapshot")
local b=g.battle
local mon={id=495,level=5,hp=17,maxHp=20,item=1,moves={{id=33,pp=5}}}
g.player.party[1]=mon
g.player.party[2]={id=83,egg=true,friendship=20,level=1,hp=10,maxHp=10,moves={}}
g.player.badges[1],g.player.badges[3]=true,true
T.check(probe.world().badges==2 and probe.world().partyCount==2,"field counters")
local banks={[70]={[495]="Snivy",[83]="Farfetch'd"},[54]={[1]="Master Ball"},[203]={[33]="Tackle"}}
g.text={get=function(_,bank,index) return (banks[bank] or {})[index] or "Test"..index end}
b.data.stat=function(_,_,index) return index end
local personal=b.data.personal
b.data.personal=function() return {abilities={65,0,0},friendship=70,exp=setmetatable({},{__index=function(_,level) return level^3 end})} end
b.move=function() return {pp=35,accuracy=100} end
b.canUse=function() return true end
local party=assert(probe.party())
T.check(party[1].species=="SNIVY" and party[1].name=="Snivy","party identifiers")
T.eq(party[1].item,"MASTER_BALL","held item")
T.eq(party[1].moves[1].id,"TACKLE","move identifier")
T.check(party[2].isEgg and not party[2].item,"egg and absent item")
T.eq(party[2].eggCycles,20,"egg cycles come from the egg's friendship counter")
g.player.party[2]=nil
party[1].moves[1].pp=1
T.eq(probe.party()[1].moves[1].pp,5,"party moves copied")
T.eq(party[1].stats.specialDefense,6,"party stats")
T.eq(party[1].experience.next,216,"party experience")
b.data.personal=personal
b.begin=function(self)
  self.p=g.player
  self.hero,self.foe=mon,{id=504,level=3,hp=12,maxHp=13,moves={}}
  self.turn,self.mode=1,"commands"
  self.panel,self.age,self.elapsed=0,0,0
  return true
end
probe.log={}
g:event(function(s) s:fight("wild",{place={background=0,terrain=5},theme={song=1128,win=1148,opening=7}}) end)
for _=1,300 do
  g:press("start")
  if probe.foe then break end
  g:update(1/60)
end
T.eq(probe.foe,504,"snapshot visible at battle start")
T.eq(probe.world(),nil,"no stale field in battle")
g:checkBattle()
local order={{source=mon,slot=mon.moves[1],target=b.foe},{source=b.foe,target=mon}}
b.stages={[mon]={},[b.foe]={}}
require("src.core.game5.BattleEvents").turnStarted(b,order)
require("src.core.game5.BattleEvents").turnStarted(b,order)
g:checkBattle()
local snap=assert(probe.read())
T.eq(snap.prompt,"menu","command selector")
T.eq(snap.enemy.moves,nil,"foe moves private")
snap.moves[1].pp=0
T.eq(probe.read().moves[1].pp,5,"battle moves detached")
T.eq(probe.read().revision,snap.revision,"stable view revision")
b.foe.hp=4
T.check(probe.read().revision>snap.revision,"damage updates revision")
b.format=1
b.allies={mon,{id=498,level=5,hp=15,maxHp=18,moves={{id=45,pp=12}}}}
b.enemies={b.foe,{id=506,level=3,hp=10,maxHp=14}}
b.hero=b.allies[2]
local double=assert(probe.read())
T.check(double.double and #double.battlers==4 and double.active==2,"second ally choosing in doubles")
T.eq(double.moves[1].pp,12,"choosing ally moves")
T.eq(double.battlers[4].moves,nil,"second foe moves private")
b.result="win"
g:checkBattle()
g:press("start")
T.eq(probe.read(),nil,"no snapshot after battle")
T.eq(probe.result,"win","public outcome")
Lifecycle.setFlag(g,300,true)
T.check(probe.flag and probe.flag.id==300 and probe.flag.value==true,"flag.changed on a new flag")
probe.flag=nil
Lifecycle.setFlag(g,300,true)
T.eq(probe.flag,nil,"flag.changed only on a change")
T.check((probe.loading or 0)>0,"save.loading before a stored profile opens")
probe.veto=true
local written,refusal=Lifecycle.write(g)
T.check(written==false and refusal=="cancelled","save.write can refuse")
probe.veto=nil
T.same(probe.log,{"battle.started","battle.turn_started","battle.ended"},"no duplicate turns or map entry")
close(g)
T.eq(g.mods,nil,"closed session detaches loader")
T.eq(probe.log[4],"session.ending","session ending delivered")
T.eq(probe.get(),nil,"old loader drops profile buckets")
Version.set("heartgold")
T.eq(probe.context(),nil,"no stale storage in another game")
T.eq(probe.world(),nil,"no stale world in another game")
Version.set("black")
local other=boot()
local fresh=assert(other.mods.exports.probe)
other.fresh=true
other:scene("field")
T.check(fresh.id~=id,"new profile gets its own identity")
T.eq(fresh.get(),3,"new profile starts with loader defaults")
T.eq(fs.read(path),saved,"starting over preserves the prior profile")
T.eq(#probe.log,4,"old callbacks not invoked")
close(other)
Field.new,Font.new=field,font
love.audio=oldAudio
Version.set(previous)
T.sdk.restoreRuntime()
T.finish("gen5_host")
