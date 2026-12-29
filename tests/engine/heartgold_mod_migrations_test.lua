-- Upgrading a HeartGold mod through the real loader and Continue menu.
-- No save.loading listener is required and a preview must never migrate.
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold mod migrations")
local Session=require("tests.support.heartgold_session")
local c=Session.start({canRestart=false})
local SaveData=c.SaveData
local path=SaveData.saveFilename("heartgold")
local seeded=assert(SaveData.load("heartgold"))
seeded.options=nil
seeded.modData={upgrade={score=4},absent={keep=true}}
seeded.meta.playthroughId="old_adventure"
assert(SaveData.save(seeded,{{id="upgrade",api=3,version="1.0.0"}}))
c.files["mods/upgrade/manifest.json"]=[[
  {"id":"upgrade","name":"Upgrade","api":3,"version":"2.0.0","games":["heartgold"],"entry":"main.lua"}
]]
c.files["mods/upgrade/main.lua"]=[[
  local mod=...
  local out=mod.exports
  out.runs=0
  mod.migrations:add("2.0.0",function(bucket,save)
    out.runs=out.runs+1
    bucket.score=bucket.score+1
    if out.bad=="player" then save.money=-1 end
    if out.bad=="metadata" then save.meta.mods[1].version="99.0.0" end
    if out.bad=="error" then error("upgrade interrupted") end
  end)
  mod.events:on("save.loaded",function() out.score=mod.save:get("score") end)
]]

local function play(bad,runs,score,version)
  local before=c.files[path]
  local g=c.play("heartgold")
  local out=assert(g.mods.exports.upgrade)
  out.bad=bad
  c.enterHgContinueMenu(g)
  T.eq(out.runs,0,"title preview leaves the upgrade pending")
  g.title:action(g,"z")
  T.eq(out.score,score,"save.loaded sees the adopted bucket")
  T.eq(g.player.money,seeded.money,"invalid edits leave the native player intact")
  T.eq(g.player.meta.playthroughId,"old_adventure","preserves playthrough identity")
  T.eq(c.files[path],before,"Continue leaves the file alone")
  g:place()
  T.eq(out.runs,runs,"placing the same player again never reruns a migration")
  T.check(g:save(),"player can still save")
  local saved=assert(SaveData.load("heartgold"))
  T.eq(saved.modData.upgrade.score,score,"only a successful migration persists")
  T.eq(saved.meta.mods[1].version,version,"the saved version follows the committed data")
  T.check(saved.modData.absent.keep,"disabled mod data survives")
  T.check(love.quit(),"back to launcher")
end
play("player",1,4,"1.0.0")
play("metadata",1,4,"1.0.0")
play("error",1,4,"1.0.0")
play(nil,1,5,"2.0.0")
play(nil,0,5,"2.0.0")
Session.restore()
T.finish()
