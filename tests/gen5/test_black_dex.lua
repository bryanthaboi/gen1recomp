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
local Services=require("src.core.game5.menu.Services")
local function wait(n)
  for _=1,n do g.time=g.time+1/60 Services.update(g,1/60) end
end
local function step(...)
  for i=1,select("#",...) do press((select(i,...))) wait(40) end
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
for _=1,90 do press("down") end
T.eq(g.regional[g.cursor],585,"the list ends at the last sighting")
T.eq(g.service.top,85,"the last page stays full")
local at=g.regional[g.cursor]
step("start")
T.eq(s.page,"main","START opens the search")
step("down","a")
T.eq(s.list.kind.field,"letter","NAME opens its list")
step("a")
T.eq(s.filters.letter,0,"A is chosen")
step("a")
T.eq(s.filters.letter,nil,"choosing it again takes it back")
step("a","b","start")
T.eq(s.page,"run","START searches")
wait(400)
T.check(s.page=="main" and not s.results and s.filters.letter==0,"nothing found keeps the criteria")
step("b")
T.check(not s.page and g.regional[g.cursor]==at,"back keeps the entry")
step("start","down","a","down","down","down","a","b","start")
wait(400)
T.same(s.results,{585},"first letter search")
T.eq(Dex.last(g),1,"filtered list length")
press("b")
T.eq(g.regional[g.cursor],585,"leaving results keeps the entry")
step("start","select")
T.same(s.filters,{order=0},"SELECT clears the criteria")
step("down","down","down","a","a","a","down","a","down","a")
T.check(s.filters.type1==1 and s.filters.type2==2,"a third type pushes out the first")
Services.tap(g,192,12)
T.check(s.filters.type1==2 and s.filters.type2==0 and s.touch,"a tap chooses a row")
wait(40)
step("select","b","b")
local function search(filters,expected,why)
  filters.order=filters.order or 0
  s.filters=filters
  T.same((require("src.core.game5.menu.DexSearch").find(g)),expected,why)
end
search({},{495,550,585},"only seen species in number order")
search({order=1},{550,585,495},"alphabetical order")
search({order=2},{585,495},"weight order excludes unowned")
search({order=5},{495,585},"height order excludes unowned")
search({type1=11,type2=0},{585},"dual types in reverse order")
search({color=3},{495,550},"green filter")
search({shape=7},{585},"four legs")
search({shape=10},{550},"the shape of a fish")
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
T.check(not p.seen["1"],"National Mode grants no sightings")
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
T.check(g.national and g.regional[25]==25,"older non-Unova sightings remain accessible")
T.eq(p.nationalDex,nil,"showing an older sighting does not award the upgrade")
press("b")
T.finish()
