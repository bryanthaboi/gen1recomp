-- Prepared profiles and wild encounter, isolated in-memory save slot.
local path=os.getenv("BLACK_ROM")
if not path then return end
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local T=require("tests.harness").suite("Black Pokédex upgrade")
local Apps=require("src.core.game5.Apps")
local Dex=require("src.core.game5.Dex")
local Party=require("src.core.game5.Party")
local Persistence=require("src.core.game5.Persistence")
local Storage=require("src.core.game5.Storage")
local Save=require("src.core.SaveData")
assert(Save.persistenceFs()==love.filesystem)
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p=g.player
p.stage,p.starter,p.name=5,495,"Test"
assert(Storage.receive(p,g.battle:mon(495,12)))
assert(Storage.receive(p,g.battle:mon(585,20,10,1)))
assert(g.battle:begin(p,"wild",{species=585,level=22,form=3}))
T.eq(p.seenLooks["495"]==1 or p.seenLooks["495"]==2,true,"receipt adds the gender")
T.same(p.dexShown["585"].form,1,"the first form seen is the one shown")
T.eq(p.dexLanguages,nil,"Unova Pokémon keep no languages")
T.eq(p.seenForms["585"],10,"receipt and encounter add distinct forms before upgrade")
assert(g.battle:begin(p,"wild",{species=550,level=10,form=1}))
T.check(p.seen["550"] and not p.caught["550"],"encounter alone grants no capture")
assert(g.battle:begin(p,"tutorial"))
T.check(not p.seen["504"],"tutorial grants no sighting")
g:scene("field")
local function open()
  g.script=coroutine.create(Apps.open)
  assert(coroutine.resume(g.script,g,3,function() end))
  assert(g.service.screen==Dex)
end
local function press(...)
  for i=1,select("#",...) do Apps.press(g,select(i,...)) end
end
open()
press("start","select","up")
T.eq(g.dex,nil,"upgrade absent")
T.eq(g.regional[g.cursor],495,"the list does not wrap")
press("right")
T.eq(g.regional[g.cursor],502,"right turns a page of seven")
T.eq(g.service.top,8,"the row on the screen stays")
press("left","left")
T.eq(g.regional[g.cursor],495,"left stops at the first entry")
press("b")
T.check(not p.postgame,"regional before upgrade")
require("src.core.game5.script.Commands")[0x1d2]({g=g})
T.check(p.dexUpgrade and not p.postgame,"upgrade is independent of national mode")
assert(Persistence.write(g,"slot2802"))
p.seenForms=nil
p.dexUpgrade=nil
g.player=assert(Persistence.read(g,"slot2802"))
p=g.player
T.check(p.dexUpgrade and p.seenForms["585"]==10,"upgrade and both forms survive save and reload")
open()
T.check(not g.national and g.dex,"upgraded regional mode")
local s=g.dex
T.eq(s.entries[584],nil,"unseen species absent")
T.eq(#s.entries[585].forms,2,"only observed forms")
T.eq(s.entries[585].forms[1].form,1,"no invented default form")
T.eq(s.entries[585].forms[2].label,g.text:get(244,718),"alternate label from bank 244")
T.eq(s.entries[550].forms[1].label,g.text:get(244,714),"striped form label")
for _=1,90 do press("down") end
T.eq(g.regional[g.cursor],585,"the list ends at the last sighting")
T.eq(g.service.top,85,"the last page stays full")
local at=g.cursor
press("start","down","right","start")
T.eq(s.page,"empty","no results for A")
press("b")
T.eq(s.page,"search","empty result returns to criteria")
press("b")
T.eq(g.cursor,at,"cancel restores selected entry")
press("start","right","right","right","start")
T.same(s.results,{585},"first letter search")
T.eq(Dex.last(g),1,"filtered list length")
press("b")
T.eq(g.regional[g.cursor],585,"leaving results keeps the entry")
local function search(filters,expected,why)
  press("start")
  s.filters=filters
  press("start")
  T.same(s.results,expected,why)
  press("b")
end
search({0,0,0,0,0,0},{495,550,585},"only seen species in number order")
search({1,0,0,0,0,0},{550,585,495},"alphabetical order")
search({2,0,0,0,0,0},{585,495},"weight order excludes unowned")
search({5,0,0,0,0,0},{495,585},"height order excludes unowned")
search({0,0,12,1,0,0},{585},"dual types in reverse order")
search({0,0,0,0,4,0},{495,550},"green filter")
search({0,0,0,0,0,1},{495,585},"obtained only")
T.eq(p.caught["550"],nil,"search does not mark caught")
press("x")
T.eq(g.dex,nil,"close discards filters")

-- A legacy record can prove individual forms, but a species flag alone
-- cannot establish which alternate was seen or even the default form.
p.seenForms=nil
p.boxes[24]={[30]={id=585,form=4}}
p.services={care={{mon={id=550,form=2}}}}
p.seen["586"]=true
open()
local entries=g.dex.entries
T.eq(#entries[586].forms,0,"no form inferred from species alone")
T.eq(entries[585].forms[1].form,1,"party proves summer")
T.eq(entries[585].forms[2].form,2,"sparse box proves legacy autumn")
T.eq(entries[550].forms[1].form,1,"Day Care proves legacy striped form")
T.eq(p.seenForms,nil,"opening the list never rewrites a profile")
press("b")
Party.sight(p,{id=586,form=6})
Party.sight(p,{id=586,form=3})
T.eq(p.seenForms["586"],8,"duplicate legacy sightings normalized")

-- Returning to the bedroom precedes Cedric's National Mode upgrade.
p.postgame=true
open()
T.check(not g.national and g.regional[1]==495,"first clear alone keeps regional numbering")
press("b")
p.nationalDex=true
open()
T.check(g.national and g.regional[1]==1,"National Mode uses full numbering")
T.eq(g.dex.entries[1],nil,"National Mode grants no sightings")
press("b")
open()
press("select")
T.check(not g.national and p.dexUnova and g.regional[1]==495,"SELECT shows the Unova list")
press("b")
open()
T.check(not g.national,"the choice stays")
press("select","b")
Party.register(p,{id=25,form=0,gender=1,shiny=true,language=3})
Party.register(p,{id=25,form=0,gender=0})
T.eq(p.seenLooks["25"],9,"a shiny female and a male")
T.eq(p.dexLanguages["25"],6,"French and English")
T.eq(p.dexShown["25"].look,8,"the first look is the one shown")
Party.sight(p,{id=585,form=2,shiny=true})
T.check(p.seenShinyForms["585"]==4 and p.seenForms["585"]==nil,"a shiny form has its own record")
Party.sight(p,{id=555,form=0})
T.eq(p.seenForms["555"],3,"a form of battle comes with its species")
p.nationalDex=nil
p.seen["25"]=true
open()
T.check(g.national and g.dex.entries[25],"older non-Unova sightings remain accessible")
T.eq(p.nationalDex,nil,"showing an older sighting does not award the upgrade")
press("b")
T.finish()
