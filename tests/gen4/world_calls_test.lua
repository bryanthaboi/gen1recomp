-- mod.world on real US maps. The game's own field runs under it.
local T=require("tests.harness").suite("HeartGold world calls")
local version=require("tests.gen4.support.johto").version
local rom=os.getenv(version:upper().."_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"),version)
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Runtime=require("src.mods.Runtime")
local Loader=require("src.mods.Loader")
local WorldAPI=require("src.world.game4.WorldAPI")
local oldEvents,oldHooks,oldErrors=Runtime.events,Runtime.hooks,Runtime.errors
local bus=Loader.new({fs={},generation=4,version=version})
Runtime.install(bus.events,bus.hooks,bus.errors)
local seen={}
for _,name in ipairs({"world.npc_spawned","world.object_toggled","map.reloaded","map.entered"}) do
  seen[name]={}
  bus.events:on(name,function(ev) table.insert(seen[name],ev) end)
end
local function last(name) return seen[name][#seen[name]] or {} end
local w
local function start(map,x,z,dir)
  local p=goldenrod(0,155)
  p.map,p.x,p.z,p.dir=map,x,z,dir or "up"
  local r=Run.new(cart,p)
  r.game.scene.height=function(_,...) return r.game.world:height(...) end
  r.game.mods,r.game.data,bus.game=bus,{},r.game
  bus.modSave=r.p.modData
  r.game.adopted={player=r.p}
  w=WorldAPI.new(r.game,"walker")
  return r
end
local function settle(r)
  for _=1,2000 do
    if not r.game.motion and r.game:roaming() then return true end
    if r.game.motion then r.game:updateMotion(1/30) elseif r.game.dialog then r.game.textTime=1e7 r.game:advance("z")
    else r.ev:update(1/30) end
  end
end
local function refused(why,ok,reason) T.check(ok==nil and reason==why,why..": "..tostring(reason)) end

local r=start(185,8,13)
T.eq(w:current().mapId,"GOLDENROD_POKECENTER_1F","current")
T.check(w:overworld()==r.game.world,"overworld")
refused("invalid map id",w:warpTo(76,1,1))
refused("unknown map: NOWHERE",w:warpTo("NOWHERE",1,1))
refused("invalid coordinates",w:warpTo("GOLDENROD",-1,1))
refused("coordinates out of bounds",w:warpTo("GOLDENROD",1,1))
refused("invalid facing",w:warpTo("GOLDENROD",352,370,"north"))
refused("unknown warp option: speed",w:warpTo("GOLDENROD",352,370,"down",{speed=1}))
refused("destination is blocked",w:warpTo("GOLDENROD_POKECENTER_1F",8,0))
refused("invalid arrival",w:warpTo("GOLDENROD",352,370,"down",{arrive="walk"}))
refused("invalid callback",w:warpTo("GOLDENROD",352,370,"down",{onDone=true}))
local done=0
T.check(w:warpTo("GOLDENROD",352,370,"left",{onDone=function() done=done+1 end}),"warpTo")
refused("world is busy",w:warpTo("GOLDENROD",352,370))
T.check(settle(r) and r:at(76,352,370) and r.p.dir=="left" and done==1,"warpTo arrives and answers once")
T.eq(last("map.entered").mapId,"GOLDENROD","and enters the map")
for _,arrive in ipairs({"teleport","fly"}) do
  T.check(w:warpTo("GOLDENROD_POKECENTER_1F",8,13,"right",{arrive=arrive,onDone=function() done=done+1 end}),arrive)
  T.check(settle(r) and r:at(185,8,13) and r.p.dir=="right",arrive.." lands")
end
T.eq(done,3,"each warp answers once")
r.game.audio.id=1234
w:warpTo("GOLDENROD",352,370,"down",{keepMusic=true,fade=false})
settle(r)
T.eq(r.p.song,1234,"keepMusic")
w:warpTo("GOLDENROD_POKECENTER_1F",8,13,"up",{onDone=function() done=done+1 end})
bus.hooks.ownerEpochs.walker=1
settle(r)
T.eq(done,3,"a reloaded mod hears nothing")

local overview=w:mapOverview()
T.eq(#overview.rows,overview.height,"overview rows")
T.eq(#overview.rows[1],overview.width,"overview columns")
T.eq(overview.rows[14]:sub(9,9),".","the player's tile")
local warps=0
for _,m in ipairs(overview.markers) do if m.kind=="warp" then warps=warps+1
  T.eq(overview.rows[m.y+1]:sub(m.x+1,m.x+1),"+","a warp on the map") end end
T.check(warps>0,"warp markers")

refused("invalid NPC definition",w:spawnNpc("GOLDENROD_POKECENTER_1F"))
refused("invalid NPC coordinates",w:spawnNpc("GOLDENROD_POKECENTER_1F",{sprite=1}))
refused("invalid NPC sprite",w:spawnNpc("GOLDENROD_POKECENTER_1F",{x=8,y=11,sprite=9999}))
refused("invalid NPC sprite",w:spawnNpc("GOLDENROD_POKECENTER_1F",{x=8,y=11,sprite=101}))
refused("invalid NPC facing",w:spawnNpc("GOLDENROD_POKECENTER_1F",{x=8,y=11,sprite=1,facing="in"}))
local before=#seen["world.npc_spawned"]
local id=w:spawnNpc("GOLDENROD_POKECENTER_1F",{x=9,y=15,sprite=1,facing="LEFT",text="TEXT_X"})
T.eq(id,"GOLDENROD_POKECENTER_1F_obj_1001","spawnNpc")
T.check(#seen["world.npc_spawned"]==before+1 and last("world.npc_spawned").npcId==id,"world.npc_spawned")
local npc=assert(w:npc("GOLDENROD_POKECENTER_1F",id))
T.eq(npc.id,id,"its handle")
local x,y=npc:position()
T.check(x==9 and y==15,"position")
T.check(not r.game.world:canStand(185,9,15,nil,r.p),"it is in the way")
T.check(npc:setPassable(true) and r.game.world:canStand(185,9,15,nil,r.p),"setPassable")
npc:setPassable(false)
local moved=0
T.check(npc:scriptMove("down",2,function() moved=moved+1 end),"scriptMove")
refused("world is busy",npc:face("up"))
settle(r)
x,y=npc:position()
T.check(x==9 and y==17 and moved==1,"scriptMove walks two tiles")
T.check(npc:marchInPlace(function() moved=moved+1 end) and settle(r) and moved==2,"marchInPlace")
x,y=npc:position()
T.check(x==9 and y==17,"on the spot")
T.check(npc:canStep("up"),"canStep")
T.check(npc:stepNow("up") and npc:isMoving(),"stepNow")
refused("already moving",npc:stepNow("up"))
for _=1,40 do require("src.core.game4.field.Wander").update(r.game,1/30) end
x,y=npc:position()
T.check(x==9 and y==16 and not npc:isMoving(),"stepNow ends")
T.check(npc:placeAt(8,12,"up") and not npc:canStep("down"),"placeAt before the player")
T.check(npc:setAppearance(2),"setAppearance")
refused("invalid sprite id",npc:setAppearance(9999))
refused("invalid direction",npc:face("in"))
local text=require("src.core.SaveData").encode({actors=r.game.world:snapshot(185)})
T.check(not text:find("obj_1001",1,true),"runtime people are not saved")
T.check(w:invalidateMap("GOLDENROD_POKECENTER_1F") and last("map.reloaded").reason=="invalidate","invalidateMap")
T.check(w:npc("GOLDENROD_POKECENTER_1F",id),"it survives a reload")
local other=WorldAPI.new(r.game,"other")
refused("NPC belongs to another mod",other:removeNpc(id))
T.check(w:removeNpc(id),"removeNpc")
refused("no such object: "..id,npc:face("up"))
refused("no such runtime NPC: 1",w:removeNpc(1))

local shown
for _,o in ipairs(r.game.world:objects(185)) do if o.flag~=0 then shown=shown or o end end
shown=shown or r.game.world:objects(185)[1]
local ref="GOLDENROD_POKECENTER_1F_obj_"..shown.id
T.check(w:toggleObject("GOLDENROD_POKECENTER_1F",ref,false),"toggleObject")
T.check(last("world.object_toggled").objName==ref and last("world.object_toggled").visible==false,"world.object_toggled")
local there
for _,o in ipairs(r.game.world:objects(185)) do there=there or o==shown end
T.check(not there,"and the person is gone")
refused("invalid object toggle",w:toggleObject("GOLDENROD_POKECENTER_1F",ref))
w:toggleObject("GOLDENROD_POKECENTER_1F",ref,true)

local fields=w:availableFieldActions()
T.check(type(fields)=="table","availableFieldActions")
refused("field action unavailable",w:useFieldAction("cut"))
refused("unknown field action option",w:useFieldAction("cut",{speed=1}))
r=start(76,352,370)
r.p.bagItems=r.p.bagItems
local Inventory=require("src.core.game4.Inventory")
Inventory.add(r.p,450,1)
local bike
for _,a in ipairs(w:availableFieldActions()) do if a.id=="bicycle" then bike=a end end
T.check(bike and bike.label=="BICYCLE","the Bicycle")
r.p.badgeSet=r.p.badgeSet or {}
r.p.badgeSet["4"]=true
r.p.party[1].moves[1]=19
T.check(w:canFly(),"canFly")
refused("destination unavailable",w:flyTo("GOLDENROD_POKECENTER_1F"))
refused("unknown map: NOWHERE",w:flyTo("NOWHERE"))

local wild=assert(w:effectiveEncounters("ROUTE_29","grass",{daytime="DAY"}))
local total=0
for name,weight in pairs(wild.dist) do T.check(type(name)=="string",name) total=total+weight end
T.eq(total,100,"the slots make a hundred")
T.check(wild.chance>0 and wild.chance<1,"chance")
T.check(not wild.dist.HOOTHOOT and w:effectiveEncounters("ROUTE_29","grass",{daytime="NITE"}).dist.HOOTHOOT,"by daytime")
refused("invalid terrain",w:effectiveEncounters("ROUTE_29","sand"))
refused("invalid encounter option",w:effectiveEncounters("ROUTE_29","grass",{hour=1}))
local off=bus.hooks:wrap("encounter.table",function(nextLink,dist,ctx)
  dist=nextLink(dist,ctx)
  T.check(ctx.mapId=="ROUTE_29" and ctx.preview and ctx.terrain=="water","encounter.table context")
  return {MEW=100}
end)
T.eq(w:effectiveEncounters("ROUTE_29","water").dist.MEW,100,"encounter.table")
off()

local fought
r.game.startBattle=function(_,species,level,after) fought={species,level} after("won") end
refused("unknown species: NOBODY",w:startWildBattle("NOBODY",5))
refused("level must be a whole number 1..100",w:startWildBattle("PIDGEY",101))
T.check(w:startWildBattle("PIDGEY",7,function() done=done+1 end) and fought[1]==16 and fought[2]==7 and done==4,"startWildBattle")
local none,why=w:replaceBlock(1,1,1)
T.check(none==nil and why:find("blocks",1,true),"replaceBlock says why")

r=start(185,8,13)
T.check(not next(r.game.world.extras or {}),"another adventure has none of the people")
Runtime.events,Runtime.hooks,Runtime.errors=oldEvents,oldHooks,oldErrors
T.finish()
