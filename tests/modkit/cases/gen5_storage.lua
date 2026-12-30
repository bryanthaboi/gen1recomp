-- Exercise both API 3 persistence scopes on the in-memory filesystem.
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.modkit")
local Version=require("src.core.GameVersion")
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Loader=require("src.mods.Loader")
local Save=require("src.core.SaveData")
local Serializer=require("src.core.SaveSerializer")
local fs=love.filesystem
local previous=Version.get()
T.sdk.captureRuntime()
Version.set("black")

fs.write("mods/probe/manifest.json",[[{"id":"probe","name":"Storage probe",
  "version":"2.0.0","entry":"main.lua","api":3,"games":["black"]}]])
fs.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.get=function() return mod.save:get("checkpoint") end
  out.set=function(n) mod.save:set("checkpoint",n) end
  out.context=function() return mod.storage:context(mod.game) end
  out.read=function() return mod.storage:read(mod.game,"note") end
  out.set(1)
  out.created,out.loaded,out.writing=0,0,0
  mod.events:on("save.created",function()
    out.created=out.created+1
    out.id=out.context().playthroughId
  end)
  mod.events:on("save.writing",function()
    out.writing=out.writing+1
    if out.pending then
      out.set(out.pending)
      out.wrote=mod.storage:write(mod.game,"note",{value=12})
      out.pending=nil
    end
  end)
  mod.events:on("save.loaded",function()
    out.loaded=out.loaded+1
    out.checkpoint=out.get()
    out.note=out.read()
  end)
]])
local function boot()
  local game={modSaveContext=Lifecycle.adventure,background="field",
    field={zone=function() return {id=391} end,tile=function() return "floor" end}}
  DSHost.start(game,"black")
  DSHost.ready(game)
  return game,assert(game.mods.exports.probe)
end
local function new(game)
  game.player=Profile.new()
  game.player.name,game.player.trainerId="Test",0
  Lifecycle.enter(game,true)
end
local function continue(game)
  game.player=assert(Persistence.read(game))
  Lifecycle.enter(game,false)
end
local function close(game)
  Lifecycle.close(game)
  Loader.endSession()
end
local path="saves/black/slot1.lua"
local protected={"saves/black/full/saves/pokeblack.sav","saves/black/partner/saves/pokeblack.sav",
  "saves/black/mods/bw1_1_00000000/data.lua"}
for _,file in ipairs(protected) do fs.write(file,file) end
Save.setActiveSlot("black","slot1")
local game,probe=boot()
T.eq(probe.context(),nil,"no storage before adventure")
new(game)
T.check(probe.id and probe.created==1 and probe.loaded==0,"one new adventure")
local id=probe.id
probe.pending=42
T.check(Lifecycle.write(game) and probe.wrote,"mod writes both scopes during save")
T.eq(probe.writing,1,"one save request")
local body=assert(fs.read(path))
T.eq(Serializer.decode(body).modData.probe.checkpoint,42,"checkpoint stored in profile")
probe.set(99)
close(game)
T.eq(probe.context(),nil,"closed adventure loses its context")
game,probe=boot()
continue(game)
T.check(probe.created==0 and probe.loaded==1,"one Continue on fresh boot")
T.eq(probe.context().playthroughId,id,"same identity across sessions")
T.eq(probe.checkpoint,42,"checkpoint restored before callback")
T.eq(probe.note.value,12,"private data restored before callback")
local write=fs.write
fs.write=function(file,bytes)
  if file==path then return false end
  return write(file,bytes)
end
probe.set(7)
local meta=game.player.meta
T.check(not Lifecycle.write(game),"failed main write reported")
fs.write=write
T.eq(game.player.meta,meta,"failed write restores metadata")
T.eq(fs.read(path),body,"failed write retains previous checkpoint")
T.eq(fs.read(path..".bak"),body,"backup verified")
continue(game)
T.eq(probe.get(),42,"uncommitted value discarded")
fs.write(path,"damaged")
continue(game)
T.eq(probe.get(),7,"valid staged checkpoint takes priority over backup")
fs.write(path..".tmp","damaged")
continue(game)
T.eq(probe.get(),42,"backup retains mod data")
T.check(Lifecycle.write(game),"save after recovery")
Save.setActiveSlot("black","slot2")
new(game)
T.check(probe.id~=id and probe.get()==1 and not probe.read(),"same trainer in new slot starts clean")
T.eq(game.adopted.slot,2,"new adventure uses selected slot")
probe.set(3)
T.check(Lifecycle.write(game),"save second adventure")
Save.setActiveSlot("black","slot1")
continue(game)
T.eq(probe.get(),42,"original checkpoint remains isolated")
T.eq(probe.read().value,12,"original storage remains isolated")
for _,file in ipairs(protected) do T.eq(fs.read(file),file,"untouched "..file) end
close(game)
Version.set(previous)
T.sdk.restoreRuntime()
T.finish("gen5_storage")
