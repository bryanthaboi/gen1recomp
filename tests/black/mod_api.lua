-- Reuse the normal input scenarios with the API 3 observation flag enabled.
-- No state writes beyond the ordinary save request in the private guest.
package.path="./?.lua;./?/init.lua;"..package.path
require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
local Cart=require("src.import.gen5.Cart")
local data=os.getenv("BLACK_DATA_ROOT") or os.getenv("BLACK_QA_ROOT").."/extract"
local cart=Cart.new(function(path)
  local file=assert(io.open(data.."/data/"..path,"rb"))
  local bytes=file:read("*a")
  file:close()
  return bytes
end)
require("src.core.GameVersion").set("black")
local game={native=core,modSaveContext=require("src.core.game5.ModSave").current,
  text=require("src.core.game5.Text").new(cart)}
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"API test",
  "version":"1.0.0","entry":"main.lua","api":3,"games":["black"]}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  for _,name in ipairs({"save.created","save.loaded","save.writing","battle.started",
      "battle.turn_started","battle.ended","map.entered"}) do
    mod.events:on(name,function(ev)
      out[name]=(out[name] or 0)+1
      if name=="save.writing" then
        mod.save:set("checkpoint",42)
        out.wrote=mod.storage:write(mod.game,"note",{value=12})
      elseif name=="save.loaded" then
        out.checkpoint=mod.save:get("checkpoint")
        out.note=mod.storage:read(mod.game,"note")
      elseif name=="battle.ended" then
        out.result=ev.result
      end
    end)
  end
  out.party=function() return mod.world:party() end
  out.battle=function() return mod.battle:snapshot() end
  out.change=function() mod.save:set("checkpoint",99) end
]])
DSHost.start(game,"black")
DSHost.ready(game)
local probe=assert(game.mods and game.mods.exports.probe,"API 3 entry did not load")
local counts={}
local send,receive=core.send,core.receive
local signals={
  [c.BLACK_MOD_NEW]="new",[c.BLACK_MOD_CONTINUE]="continue",
  [c.BLACK_MOD_SAVING]="saving",[c.BLACK_MOD_SAVED]="saved",
  [c.BLACK_MOD_BATTLE]="battle",[c.BLACK_MOD_TURN]="turn",[c.BLACK_MOD_RESULT]="result",
}
function core:send()
  self.input.flags=bit.bor(self.input.flags,c.BLACK_MODS)
  return send(self)
end
function core:receive(wait)
  local ok,err=receive(self,wait)
  if ok then
    game.loading=f.save_status==3 or f.save_status==4
    Lifecycle.received(game)
  end
  if ok and f.mod_events~=0 then
    for flag,name in pairs(signals) do
      if bit.band(f.mod_events,flag)~=0 then
        counts[name]=(counts[name] or 0)+1
        print("Black mod event",name,f.frame,f.slot,f.zone)
      end
    end
  end
  return ok,err
end

if os.getenv("BLACK_CONTINUE")=="1" then
  F(355)
  assert(free() and f.zone==112,"use the Move Family checkpoint")
  local trainer=f.mod_trainer
  assert(bit.band(f.mod_events,c.BLACK_MOD_PROFILE)~=0 and f.slot>=1)
  assert(f.mod_party_count==5 and f.mod_party[0].species==500,"expected Emboar")
  assert(f.mod_party[0].moves[0]~=0 and f.mod_party[0].max_hp>=f.mod_party[0].hp)
  local party=assert(probe.party())
  assert(#party==5 and party[1].species=="EMBOAR" and party[1].moves[1].id)
  assert(probe["save.loaded"]==1 and not probe.checkpoint and not probe.note)
  save()
  assert(counts.saving==1 and counts.saved==1,"one successful save")
  assert(probe["save.writing"]==1 and probe.wrote,"mod sees the active playthrough")
  probe.change()
  T(0,c.BLACK_LOAD)
  F(355)
  assert(free() and f.zone==112 and trainer==f.mod_trainer)
  assert(counts.continue==2 and not counts.new,"one Continue on each boot")
  assert(probe["save.loaded"]==2 and not probe["save.created"])
  assert(probe.checkpoint==42 and probe.note.value==12,"both storage scopes restored")
  assert(probe["map.entered"]==2,"one field entry on each boot")
  print("Black Mod API profile, party, save and reload passed")
else
  dofile("tests/black/single_intro.lua")
  assert(counts.new==1 and not counts.continue,"one New Game")
  assert(probe["save.created"]==1 and not probe["save.loaded"],"one public New Game")
  assert(counts.battle==1 and f.mod_battle_count==2,"two combatants against Bianca")
  local ally,foe=f.mod_battle[0],f.mod_battle[1]
  assert(ally.species==498 and ally.moves[0]~=0 and foe.moves[0]==0,"visible moves only")
  local battle=assert(probe.battle())
  assert(battle.player.species=="TEPIG" and battle.moves[1].id and not battle.enemy.moves)
  assert(M(7000,"A",16,function() return counts.result end),"battle did not end")
  assert(counts.turn and counts.result==1,"turns and one result")
  assert(probe["battle.started"]==1 and probe["battle.turn_started"]==counts.turn)
  assert(probe["battle.ended"]==1 and probe.result,"public outcome")
  print("Black Mod API New Game, battle snapshot, turns and outcome passed")
end
DSHost.close(game)
