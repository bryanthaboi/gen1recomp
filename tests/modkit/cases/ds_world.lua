package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local DSWorld=require("src.mods.DSWorld")
local DSHooks=require("src.mods.DSHooks")
local Version=require("src.core.GameVersion")
local Dialogue=require("src.core.game4.Dialogue")
local previous,message=Version.get(),Dialogue.message
T.sdk.captureRuntime()
Dialogue.message=function(_,bank,index)
  return bank==750 and index==57 and "Surf" or bank.." "..index
end

local entry=[[
  local mod=...
  local out=mod.exports
  out.seen,out.answer={}, {}
  for _,name in ipairs({"world.npc_spawned","world.trainer_engaged","world.boulder_moved","world.blacked_out",
      "script.started","script.ended","world.object_toggled","map.reloaded"}) do
    mod.events:on(name,function(ev) out.seen[#out.seen+1]=name out[name]=ev end)
  end
  for _,name in ipairs({"movement.collision","movement.speed","warp.destination","world.talk","trainer.before_battle",
      "fieldmove.eligibility","script.command","catch.nickname","catch.party_full","world.follower.spawn","encounter.table"}) do
    out[name.." ok"]=mod:supports("hooks",name)
    mod.hooks:wrap(name,function(nextLink,...)
      out[name]={...}
      if out.answer[name] then return out.answer[name](nextLink,...) end
      return nextLink(...)
    end)
  end
]]

local function exercise(version,game,maps)
  local tag=version..": "
  T.eq(DSWorld.collision(game,true,"up"),true,tag.."no mods, no change")
  love.filesystem.write("mods/probe/manifest.json",([[{"id":"probe","name":"World","version":"1.0",
    "api":3,"games":["%s"],"entry":"main.lua"}]]):format(version))
  love.filesystem.write("mods/probe/main.lua",entry)
  Version.set(version)
  DSHost.start(game,version)
  local probe=assert(game.mods and game.mods.exports.probe,version)
  local answer=probe.answer
  local p=game.player

  T.eq(DSWorld.collision(game,false,"left","entity"),false,tag.."movement.collision keeps the answer")
  local ctx=probe["movement.collision"][2]
  T.same({ctx.map.id,ctx.dir,ctx.fromX,ctx.fromY,ctx.toX,ctx.toY,ctx.reason},
    {maps.here,"left",5,6,4,6,"entity"},tag.."movement.collision context")
  answer["movement.collision"]=function() return true end
  T.eq(DSWorld.collision(game,false,"left"),true,tag.."movement.collision opens a tile")

  T.eq(DSWorld.speed(game,0.16,{running=false}),0.16,tag.."movement.speed keeps the exact time")
  T.eq(probe["movement.speed"][1],10,tag.."movement.speed counts frames")
  answer["movement.speed"]=function(_,frames) return frames/2+0.9 end
  T.eq(DSWorld.speed(game,0.16,{}),5/60,tag.."movement.speed floors")
  answer["movement.speed"]=function() return -4 end
  T.eq(DSWorld.speed(game,0.16,{}),1/60,tag.."movement.speed is at least a frame")
  answer["movement.speed"]=function() return 0/0 end
  T.eq(DSWorld.speed(game,0.16,{}),0.16,tag.."movement.speed ignores NaN")

  T.eq(DSWorld.warp(game,maps.there,1,2,{x=5,y=6}),nil,tag.."warp.destination keeps the door")
  T.same({probe["warp.destination"][1],probe["warp.destination"][4].lastMap},{maps.thereId,maps.here},
    tag.."warp.destination names both maps")
  answer["warp.destination"]=function(_,_,x,y) return maps.here,x+1,y+1 end
  T.same({DSWorld.warp(game,maps.there,1,2,{x=5,y=6})},{p.map,2,3},tag.."warp.destination moves it")
  answer["warp.destination"]=function(_,_,x,y) return "NOWHERE",x,y end
  T.eq(DSWorld.warp(game,maps.there,1,2,{x=5,y=6}),nil,tag.."an unknown map keeps the door")

  local spoke=0
  local function talk() spoke=spoke+1 return "talked" end
  local result,claimed=DSWorld.talk(game,{id=3},talk)
  T.check(result=="talked" and claimed==false,tag.."world.talk lets the npc speak")
  answer["world.talk"]=function() end
  result,claimed=DSWorld.talk(game,{id=3},talk)
  T.check(result==nil and claimed==true and spoke==1,tag.."world.talk claims the press")

  local log={}
  local valid=true
  local function battle() return DSWorld.beforeBattle(game,{trainerClass=2,partyIndex=9,trainerId=9,npcId=3},
    function() return valid end,function() log[#log+1]="start" end,function() log[#log+1]="cancel" end) end
  T.eq(battle(),false,tag.."trainer.before_battle starts at once")
  T.same(log,{"start"},tag.."one battle")
  local go
  answer["trainer.before_battle"]=function(_,_,_,continue) go=continue return true end
  T.eq(battle(),true,tag.."trainer.before_battle holds it")
  T.eq(#log,1,tag.."nothing starts while held")
  T.eq(probe["trainer.before_battle"][2].mapId,maps.here,tag.."trainer.before_battle has the map")
  T.check(go({cancel=true}) and not go(),tag.."continue works once")
  T.same(log,{"start","cancel"},tag.."and can cancel")
  battle() valid=false
  T.eq(go(),false,tag.."a stale continue does nothing")
  T.eq(#log,2,tag.."no late battle")

  local function first() return p.party[1] end
  T.eq(DSWorld.moveUser(game,57,first),p.party[1],tag.."fieldmove.eligibility keeps the user")
  T.eq(probe["fieldmove.eligibility"][1],"SURF",tag.."fieldmove.eligibility names the move")
  answer["fieldmove.eligibility"]=function(_,_,c) return c.party[2] end
  T.eq(DSWorld.moveUser(game,57,first),p.party[2],tag.."fieldmove.eligibility picks another")
  answer["fieldmove.eligibility"]=function() end
  T.eq(DSWorld.moveUser(game,57,first),nil,tag.."or nobody")

  DSWorld.spawned(game,{{id=1},{id=2}})
  T.eq(probe["world.npc_spawned"].npcId,2,tag.."world.npc_spawned")
  DSWorld.engaged(game,{id=2},7,40,{distance=3,facing="up"})
  T.check(probe["world.trainer_engaged"].trainerId==40 and probe["world.trainer_engaged"].sight.distance==3,
    tag.."world.trainer_engaged")
  DSWorld.boulder(game,4,8,9)
  T.same({probe["world.boulder_moved"].npcId,probe["world.boulder_moved"].x,probe["world.boulder_moved"].y},{4,8,9},
    tag.."world.boulder_moved")
  DSWorld.toggled(game,maps.thereId,6,false)
  local toggled=probe["world.object_toggled"]
  T.same({toggled.mapId,toggled.objName,toggled.visible},{maps.thereId,6,false},tag.."world.object_toggled")
  DSWorld.reloaded(game,maps.thereId)
  T.same({probe["map.reloaded"].mapId,probe["map.reloaded"].reason},{maps.thereId,"invalidate"},tag.."map.reloaded")

  local dist={MEW=100}
  T.eq(DSWorld.encounterTable(game,dist,maps.here,"grass").MEW,100,tag.."encounter.table keeps the table")
  T.same({probe["encounter.table"][2].mapId,probe["encounter.table"][2].terrain,probe["encounter.table"][2].preview},
    {maps.here,"grass",true},tag.."encounter.table context")
  answer["encounter.table"]=function() return {ABRA=50} end
  T.same(DSWorld.encounterTable(game,dist,maps.here,"grass"),{ABRA=50},tag.."encounter.table replaces it")
  answer["encounter.table"]=function() return 3 end
  T.eq(DSWorld.encounterTable(game,dist,maps.here,"grass"),dist,tag.."encounter.table ignores a non-table")

  DSWorld.blackedOut(game,maps.there,3,4)
  T.eq(probe["world.blacked_out"].healTarget.map,maps.thereId,tag.."world.blacked_out")

  local script=DSWorld.scriptStarted(game,12,{id=2})
  T.eq(probe["script.started"].key,12,tag.."script.started")
  DSWorld.scriptEnded(game,script,true)
  T.check(probe["script.ended"].completed and probe["script.ended"].key==12,tag.."script.ended")

  local b={game=game,player=p}
  T.eq(DSHooks.nickname(b,p.party[1],"X"),true,tag.."catch.nickname asks")
  answer["catch.nickname"]=function() return "LONGERTHANTEN" end
  T.eq(DSHooks.nickname(b,p.party[1],"X"),"LONGERTHAN",tag.."catch.nickname is clipped")
  answer["catch.nickname"]=function() return false end
  T.eq(DSHooks.nickname(b,p.party[1],"X"),false,tag.."catch.nickname keeps the name")
  T.eq(DSHooks.partyFull(b,p.party[1],"X"),false,tag.."catch.party_full leaves it to the box")
  answer["catch.party_full"]=function() return true end
  T.eq(DSHooks.partyFull(b,p.party[1],"X"),true,tag.."catch.party_full claims it")
  T.eq(probe["script.command ok"],version=="heartgold",tag.."script.command belongs to HeartGold")
  T.eq(probe["world.follower.spawn ok"],version=="heartgold",tag.."world.follower.spawn belongs to HeartGold")

  local count=#probe.seen
  DSHost.close(game)
  DSWorld.boulder(game,4,8,9)
  T.eq(#probe.seen,count,tag.."nothing after the session")
end

local function text() return {get=function(_,bank,id) return id==57 and "Surf" or bank.." "..id end} end
local species={stat=function() return 1 end,personal=function() return {} end,move=function() return {} end,item=function() return {} end}
local function party() return {{id=495,species=495,moves={}},{id=498,species=498,moves={}}} end
exercise("heartgold",{cart={member=function() return ("\0"):rep(512) end},text=text(),player={map=74,x=5,z=6,party=party()}},
  {here="AZALEA",there=76,thereId="GOLDENROD"})
exercise("black",{text=text(),player={map="a",x=5,y=6,party=party()},battle={data=species},field={
  zone=function(_,map) return ({a={id=10},b={id=11}})[map] end,
  mapName=function(_,id) return ({[10]="a",[11]="b"})[id] end}},
  {here="ZONE_10",there="b",thereId="ZONE_11"})
Dialogue.message=message
require("src.mods.Loader").endSession()
T.sdk.restoreRuntime()
Version.set(previous)
T.finish("ds_world")
