local T=require("tests.harness").suite("Johto restart isolation")
local Game=require("src.core.Game4")
local Audio=require("src.core.game4.Audio")
local Frontier=require("src.core.game4.frontier.App")
local Profile=require("src.core.game4.Profile")
local Scene=require("src.core.game4.Scene")
local Title=require("src.core.game4.Title")
local State=require("src.core.game4.State")

-- Keep the real slot/session lifecycle, without loading a cartridge or GPU.
local scene,title,open,nextSlot=Scene.new,Title.new,Profile.open,Profile.nextSlot
Scene.new=function(_,world) return {world=world} end
Profile.open=function() return nil end
Profile.nextSlot=function() return nil end
Title.new=function()
  return {startOpening=function(self,g)
    self.open=true
    T.check(not g.audio.radio and not g.audio.theme and not g.audio.override
      and not g.audio.gameBoy,"opening music starts with a clean sound selection")
  end}
end
for _,version in ipairs({"heartgold","soulsilver"}) do
for _,source in ipairs({"credits","frontier"}) do
  local g=Game.new(version)
  g.cart={version=version}
  g.audio=Audio.new(g.cart)
  local world={}
  g.world,g.scene=world,{world=world}
  g.mods={modSave={journal={count=1}}}
  State.close(g)
  g.player={meta={playthroughId="restart-test"},modData={journal={count=9}}}
  State.adopt(g,false)
  local before=g.titleRevision or 0
  local old=g.player
  local fields={"pc","events","bikeLocked","dowsing","frontier","lowerMenu","bagPlace","union",
    "entered","judged","asks","keepSong","scratched","saveDesk","route","phone","ice","slide","bike","extraKey","itemKey","shortcutHint"}
  for _,name in ipairs(fields) do g[name]={} end
  g.audio.theme,g.audio.override,g.audio.radio,g.audio.gameBoy=function() end,1010,1,{}
  g.audio.duck,g.audio.duckRamp=0.5,{}
  g.events.thread=coroutine.create(function() end)
  if source=="frontier" then
    Frontier.restart({game=g})
  else
    g:restart()
  end
  T.check(g.title.open and not g.player and not g.adopted,source.." returns to title")
  T.eq(g.titleRevision,before+1,source.." closes the adventure once")
  T.check(g.world~=world and g.scene.world==g.world,"a new scene uses the new world")
  T.eq(g.mods.modSave.journal.count,1,"the title uses the loader defaults")
  T.eq(old.modData.journal.count,9,"the old adventure keeps its own data")
  T.check(g.audio.duck==1 and not g.audio.duckRamp,"field volume ducking ended")
  for _,name in ipairs(fields) do T.eq(g[name],nil,source.." clears "..name) end
end
end
Scene.new,Title.new,Profile.open,Profile.nextSlot=scene,title,open,nextSlot
T.finish()
