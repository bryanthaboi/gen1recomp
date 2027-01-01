-- mod.world on real US maps. The game's own field runs under it.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("[skip] Black world calls (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
-- Keep everyone where the events put them while this drives the field.
require("src.core.game5.field.Idle").update=function() end
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
for _,id in ipairs({"walker","other"}) do
  love.filesystem.write("mods/"..id.."/manifest.json",([[{"id":"%s","name":"World","version":"1.0",
    "api":3,"games":["black"],"entry":"main.lua"}]]):format(id))
  love.filesystem.write("mods/"..id.."/main.lua",[[
    local mod=...
    mod.exports.world,mod.exports.seen,mod.exports.hooks=mod.world,{},mod.hooks
    for _,name in ipairs({"world.npc_spawned","world.object_toggled","map.reloaded","map.entered","battle.started"}) do
      mod.exports.seen[name]={}
      mod.events:on(name,function(ev) table.insert(mod.exports.seen[name],ev) end)
    end
  ]])
end
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not g.mods then DSHost.start(g,"black") end
local out=assert(g.mods and g.mods.exports.walker)
local w,seen=out.world,out.seen
local function last(name) return seen[name][#seen[name]] or {} end
local p=g.player
p.stage,p.starter,p.name,p.season,p.townMap,p.gender=5,495,"Test",1,true,"boy"
p.party[1],p.party[2]=g.battle:mon(497,50,20),g.battle:mon(504,20,20)
g:scene("field")
g:place({map="zone:319",x=754,y=634,dir="up"})
Lifecycle.enter(g,true)

local function settle(stop)
  for _=1,6000 do
    if stop and stop() then return true end
    if g.mode=="dialogue" then g:keypressed("z") g:keyreleased("z") end
    g:step(1/60)
    if not stop and not g.script and not g.motion and g.mode=="field" then return true end
  end
end
local function refused(why,ok,reason) T.check(ok==nil and reason==why,why..": "..tostring(reason)) end
local here="ZONE_319"
local function open(x,y)
  local kind=g.field:tile(p,x,y)
  return (kind=="floor" or kind=="grass") and not (x==p.x and y==p.y)
end
local function run(length)
  for r=1,12 do
    for y=p.y-r,p.y+r do
      for x=p.x-r,p.x+r do
        local fits=true
        for i=0,length do fits=fits and open(x,y+i) end
        if fits then return x,y end
      end
    end
  end
end
local sx,sy=run(3)
T.check(sx,"open ground to work on")

T.eq(w:current().mapId,here,"current")
T.check(w:overworld()==g.field,"overworld")
refused("invalid map id",w:warpTo(319,1,1))
refused("unknown map: NOWHERE",w:warpTo("NOWHERE",1,1))
refused("coordinates out of bounds",w:warpTo(here,1,1))
refused("invalid facing",w:warpTo(here,sx,sy,"north"))
refused("unknown warp option: speed",w:warpTo(here,sx,sy,"down",{speed=1}))
local done=0
T.check(w:warpTo(here,sx,sy,"left",{onDone=function() done=done+1 end}),"warpTo")
refused("world is busy",w:warpTo(here,sx,sy))
T.check(settle() and p.x==sx and p.y==sy and p.dir=="left" and done==1,"warpTo arrives and answers once")
T.eq(last("map.reloaded").reason,"warp","map.reloaded after a warp")
local bx,by
for y=sy-12,sy+12 do for x=sx-12,sx+12 do
  if not bx and g.field:mapName(select(2,g.field:gridCell(p,x,y)))==p.map
    and g.field:tile(p,x,y)=="wall" then bx,by=x,y end
end end
refused("destination is blocked",w:warpTo(here,bx,by))
g.track=1234
w:warpTo(here,754,634,"up",{keepMusic=true,fade=false})
T.check(settle() and p.x==754 and g.track==1234,"keepMusic")

local overview=w:mapOverview()
T.eq(#overview.rows,overview.height,"overview rows")
T.eq(#overview.rows[p.y+1],overview.width,"overview columns")
T.eq(overview.rows[p.y+1]:sub(p.x+1,p.x+1),".","the player's tile")
for _,m in ipairs(overview.markers) do
  T.check(m.kind=="warp" or m.kind=="item" or m.kind=="hidden" or m.kind=="trainer" and m.defeated==false,"marker "..tostring(m.kind))
end
local maps=w:liveMaps()
T.check(maps[1].mapId==here and maps[1].active,"liveMaps")

refused("invalid NPC definition",w:spawnNpc(here))
refused("invalid NPC sprite",w:spawnNpc(here,{x=sx,y=sy,sprite=65000}))
local model
for number,texture in pairs(g.field.models) do
  if texture>0 and (not model or number<model) then model=number end
end
local before=#seen["world.npc_spawned"]
local id=w:spawnNpc(here,{x=sx,y=sy,sprite=model,facing="LEFT"})
T.eq(id,here.."_obj_1001","spawnNpc")
T.check(#seen["world.npc_spawned"]==before+1 and last("world.npc_spawned").npcId==id,"world.npc_spawned")
local npc=assert(w:npc(here,id))
local x,y=npc:position()
T.check(x==sx and y==sy,"position")
T.check(not open(sx,sy),"it is in the way")
T.check(npc:setPassable(true) and open(sx,sy),"setPassable")
npc:setPassable(false)
local moved=0
T.check(npc:scriptMove("down",2,function() moved=moved+1 end),"scriptMove")
refused("world is busy",npc:face("up"))
T.check(settle(),"scriptMove ends")
x,y=npc:position()
T.check(x==sx and y==sy+2 and moved==1,"scriptMove walks two tiles")
T.check(npc:marchInPlace(function() moved=moved+1 end) and settle() and moved==2,"marchInPlace")
T.check(npc:canStep("up"),"canStep")
T.check(npc:stepNow("up") and npc:isMoving(),"stepNow")
refused("already moving",npc:stepNow("up"))
for _=1,40 do g:step(1/60) end
x,y=npc:position()
T.check(x==sx and y==sy+1 and not npc:isMoving(),"stepNow ends")
T.check(npc:placeAt(sx,sy,"up"),"placeAt")
T.check(npc:setAppearance(model),"setAppearance")
refused("invalid sprite id",npc:setAppearance(65000))
T.check(not require("src.core.SaveData").encode(p):find("obj_1001",1,true),"runtime people are not saved")
T.check(w:invalidateMap(here) and last("map.reloaded").reason=="invalidate","invalidateMap")
T.check(w:npc(here,id),"it survives a reload")
refused("NPC belongs to another mod",g.mods.exports.other.world:removeNpc(id))
T.check(w:removeNpc(id),"removeNpc")
refused("no such object: "..id,npc:face("up"))

local shown
for _,o in ipairs(g.field:actors(p)) do if not o.rail then shown=shown or o end end
local ref=here.."_obj_"..shown.id
local function there()
  for _,o in ipairs(g.field:actors(p)) do if o.id==shown.id then return true end end
  return false
end
T.check(w:toggleObject(here,ref,false) and not there(),"toggleObject hides")
T.check(last("world.object_toggled").objName==ref and last("world.object_toggled").visible==false,"world.object_toggled")
T.check(w:toggleObject(here,ref,true) and there(),"toggleObject shows")
T.check(require("src.core.game5.Services").valid(p,g.battle,g.field),"the save still checks out")

T.eq(#w:availableFieldActions(),0,"no field move here")
refused("field action unavailable",w:useFieldAction("cut"))
T.eq(w:canFly(),false,"nobody can fly")
refused("fly unavailable",w:flyTo(here))

local wild=assert(w:effectiveEncounters(here,"grass",{season="SPRING"}))
local total=0
for name,weight in pairs(wild.dist) do T.check(type(name)=="string",tostring(name)) total=total+weight end
T.eq(total,100,"the slots make a hundred")
T.check(wild.chance>0 and wild.chance<1,"chance")
refused("invalid encounter option",w:effectiveEncounters(here,"grass",{daytime="DAY"}))
local off=out.hooks:wrap("encounter.table",function(nextLink,dist,ctx)
  nextLink(dist,ctx)
  T.check(ctx.mapId==here and ctx.preview and ctx.terrain=="water","encounter.table context")
  return {MEW=100}
end)
T.eq(w:effectiveEncounters(here,"water").dist.MEW,100,"encounter.table")
if type(off)=="function" then off() end

refused("unknown species: NOBODY",w:startWildBattle("NOBODY",5))
local result
T.check(w:startWildBattle("PATRAT",7,function(r) result=r or "done" end),"startWildBattle")
T.check(settle(function() return g.mode=="battle" end),"the battle opens")
T.check(g.battle.foe.id==504 and g.battle.foe.level==7,"with the Pokémon asked for")
g.battle.result="win"
g:checkBattle()
T.check(settle() and result~=nil,"and answers when it ends")
local none,why=w:replaceBlock(1,1,1)
T.check(none==nil and why:find("blocks",1,true),"replaceBlock says why")
T.finish("Black world calls")
