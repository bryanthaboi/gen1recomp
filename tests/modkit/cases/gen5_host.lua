-- The full Black host with its reusable worker reply buffer, no ROM or saves.
package.path="./?.lua;./?/init.lua;"..package.path
local ffi=require("ffi")
local C=require("src.core.game5.native.Client").bind()
local T=require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local Game=require("src.core.game5.native.Game")
local GameVersion=require("src.core.GameVersion")
local Preferences=require("src.core.game4.Preferences")
local previous=GameVersion.get()
GameVersion.set("black")
T.sdk.captureRuntime()

love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Black probe",
  "version":"1.0.0","entry":"main.lua","api":3,"games":["black"]}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.events={}
  out.current=function() return mod.world:current() end
  out.party=function() return mod.world:party() end
  out.supports=function(name) return mod:supports("world",name) end
  out.warp=function() return mod.world:warpTo("ZONE_1",1,1) end
  mod.events:on("game.ready",function(ev) out.ready=ev.game==mod.game end)
  for _,name in ipairs({"map.entered","map.exited","world.stepped"}) do
    mod.events:on(name,function(ev)
      out.events[#out.events+1]={name=name,ev=ev,location=out.current()}
    end)
  end
  mod.hooks:wrap("input.step",function(next,game,dt)
    out.dt=dt
    mod.input:tap(game,"a")
    return next(game,dt)
  end)
  mod.hooks:wrap("core.logic_speed",function(next,game) return 2*next(game) end)
  mod.hooks:wrap("render.hud",function(next,game,view)
    out.view=view
    return next(game,view)
  end)
]])

local function noop() end
local game=Game.new()
local f=ffi.new("BlackFrame")
game.native={frame=f,input=ffi.new("BlackInput"),close=noop}
game.host=require("src.core.SaveData").defaultOptions()
game.input:init(true)
game.audio={queue=noop,flush=noop,stop=noop}
game.speedOverride=1
DSHost.start(game,"black")
DSHost.ready(game)
local probe=assert(game.mods and game.mods.exports.probe,"Black mod did not load")
T.check(probe.ready,"game.ready and mod.game refer to the same host")
T.eq(probe.current(),nil,"no location during startup")
T.eq(probe.supports("current"),true,"location advertised")
T.eq(probe.supports("party"),true,"party advertised")
T.eq(probe.supports("warpTo"),false,"no mutation capability")
local ok,why=probe.warp()
T.check(ok==nil and why:find("Black"),"unsupported operations explain why")

local field=C.BLACK_IN_GAME+C.BLACK_FIELD+C.BLACK_GRID+C.BLACK_FREE
f.gift_status,f.slot,f.zone,f.x,f.z,f.height,f.direction=-100,1,391,5,6,16,2
f.party,f.money,f.badges=2,5000,3
local function reply(flags)
  f.frame,f.flags=f.frame+1,flags or field
  game:received()
end
reply(C.BLACK_TITLE_MENU)
T.eq(probe.current(),nil,"no location at title")
T.eq(probe.party(),nil,"no party at title")
reply()
local events=probe.events
T.eq(events[1].name,"map.entered","initial field announced")
T.eq(events[1].ev.via,"boot","initial field has no source")
local p=events[1].location
T.eq(p.mapId,"ZONE_391","public map ID")
T.eq(p.facing,"left","native direction")
T.check(p.x==5 and p.y==6 and p.elevation==16,"field coordinates")
T.check(p.partyCount==2 and p.money==5000 and p.badges==3,"field counters")
p.block.tileSize,p.x=999,0
T.check(probe.current().block.tileSize==16 and probe.current().x==5,"detached location")
T.eq(game:keys(),1,"mod tap is seen by this input sample")
T.check(probe.dt>0.016 and probe.dt<0.017,"one DS tick")
T.eq(game:logicSpeed(),2,"speed hook wraps normal logic speed")

T.eq(probe.party(),nil,"a missing snapshot is not an empty party")
local banks={[70]={[495]="Snivy",[83]="Farfetch’d"},[54]={[1]="Master Ball"},[203]={[33]="Tackle"}}
game.text={get=function(_,bank,index) return assert(banks[bank][index]) end}
local first=f.mod_party[0]
first.species,first.item,first.level,first.hp,first.max_hp=495,1,7,9,23
first.attack,first.defense,first.speed,first.special_attack,first.special_defense=12,13,14,15,16
first.moves[0],first.pp[0]=33,17
f.mod_party[1].species,f.mod_party[1].is_egg=83,1
f.mod_party_count=f.party
local party=assert(probe.party())
T.eq(#party,2,"every active slot")
T.eq(party[1].species,"SNIVY","species ID")
T.eq(party[1].name,"Snivy","species display name")
T.eq(party[1].item,"MASTER_BALL","held item")
T.check(party[1].level==7 and party[1].hp==9 and party[1].maxHp==23,"level and health")
T.eq(party[1].stats.specialDefense,16,"native stats")
T.eq(party[1].moves[1].id,"TACKLE","move ID")
T.eq(party[1].moves[1].pp,17,"remaining PP")
T.check(party[2].isEgg and party[2].species=="FARFETCHD" and not party[2].item,"egg and absent item")
party[1].moves[1].pp,party[1].stats.speed=0,0
T.check(probe.party()[1].moves[1].pp==17 and probe.party()[1].stats.speed==14,"detached nested tables")
f.mod_party_count,f.party=7,7
T.eq(probe.party(),nil,"reject an out-of-range worker count")
f.mod_party_count,f.party=0,0
T.eq(#probe.party(),0,"empty party before the starter")

f.x=4
reply(field+C.BLACK_MOVING)
T.eq(#events,1,"moving frame has not landed")
reply()
reply()
T.eq(#events,2,"one step for a completed move")
T.eq(events[2].name,"world.stepped","step event")
T.eq(events[2].ev.x,4,"landing tile")
reply(C.BLACK_IN_GAME+C.BLACK_BATTLE)
T.eq(probe.current(),nil,"no stale field in battle")
f.x=3
reply()
T.eq(#events,2,"no inferred step or map change across a battle")
f.zone=392
reply()
T.eq(events[3].name,"map.exited","exit before entry")
T.eq(events[3].ev.toMapId,"ZONE_392","destination")
T.eq(events[4].ev.fromMapId,"ZONE_391","previous zone")
game.player=2
reply()
T.check(events[5].location.player==2 and events[5].ev.fromMapId==nil,"separate local console")
f.save_status=3
reply()
T.eq(probe.current(),nil,"the reload reply belongs to the old worker")
T.eq(probe.party(),nil,"old party is unavailable during reload")
f.save_status,f.slot=0,2
reply()
T.check(events[6].location.slot==2 and events[6].ev.fromMapId==nil,"fresh slot after reload")

local function screen() return love.graphics.newCanvas(512,384) end
game.canvas,game.bottom,game.dualScreen=screen(),screen(),true
game.textures,game.screens={screen(),screen()},{screen(),screen()}
game.touchControls={draw=noop,reset=noop,setHotkeyHandler=noop,keepClear=noop}
game.fitPad=noop
game.androidView={k=0.5,x=8,y=20,bar=0}
game.hint=nil
game:draw()
local view=Preferences.hudViewport(game)
T.eq(probe.view.gameX,8+view.gameX/2,"HUD follows Android offset")
T.eq(probe.view.gameHeight,view.gameHeight/2,"HUD follows Android scaling")
game:reset()
T.eq(game.mods,nil,"reset detaches the loader")
T.eq(game:logicSpeed(),1,"speed restored")
require("src.mods.Loader").endSession()
T.sdk.restoreRuntime()
GameVersion.set(previous)
T.finish("gen5_host")
