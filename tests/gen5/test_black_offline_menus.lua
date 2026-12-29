-- Real choice coroutines, cartridge data and an in-memory profile. Observe
-- the text and sprite sent to the LCD without requiring a graphics context.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black offline menus")
require("src.core.GameVersion").set("black")
local Apps=require("src.core.game5.Apps")
local Dex=require("src.core.game5.Dex")
local Inventory=require("src.core.game5.Inventory")
local Storage=require("src.core.game5.Storage")
local Persistence=require("src.core.game5.Persistence")
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local path=os.getenv("BLACK_ROM")
if not path then return print("Black offline menu data skipped (set BLACK_ROM)") end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p,b=g.player,g.battle
p.name,p.stage,p.starter="Test",5,495
local mon=b:mon(495,35,15)
local other=b:mon(585,22,10,1)
assert(Storage.receive(p,mon))
assert(Storage.receive(p,other))
g:place{map="town",x=782,y=750,dir="down"}
function g:say(text) self.message=text end
function g:ask() return self.answer end
local function press(...)
  for i=1,select("#",...) do g:press(select(i,...)) end
end
local function menu(i) g:event(Apps.open,i,function() end) end
local function row(label)
  for i,entry in ipairs(g.service.rows) do
    if type(entry)=="table" and entry.label==label then 
      g.service.menu=i
      press("a")
      for _=1,8 do g:step(1/60) end
      return
    end
  end
  error("no row "..label)
end
local function home()
  for _=1,60 do
    if not g.script then return end
    if g.mode=="services" then press("b") end
    if g.script then g:step(1/60) end
  end
end
local function choose(label)
  for i,row in ipairs(g.service.rows) do
    if row==label then
      while g.service.index~=i do press("down") end
      return press("a")
    end
  end
  error("missing choice "..label)
end

local first,second=mon.moves[1],mon.moves[2]
first.pp=2
menu(1)
press("a")
row("SUMMARY")
local Summary=require("src.core.game5.menu.Summary")
T.check(g.service.screen==Summary and g.service.mon==mon and g.service.page==0,"Summary opens on the info page")
press("right","a")
T.check(g.service.page==1 and g.service.select.index==1,"A on the moves page selects a move")
press("a","b")
T.check(mon.moves[1]==first and g.service.select and not g.service.select.picked,"B lets go of the picked move")
press("a","a")
T.check(mon.moves[1]==first and not g.service.select.picked,"picking the same move again changes nothing")
press("a","down","a")
T.check(mon.moves[2]==first and mon.moves[1]==second and mon.moves[2].pp==2,"swap entire move slots")
press("b")
T.check(g.service and not g.service.select,"B leaves the move list first")
home()
T.check(not g.script and g.mode=="field","summary returns to field")

local function boxes(mode)
  g:event(function() require("src.core.game5.menu.Boxes").open(g,mode) end)
end
boxes("deposit")
press("a","a","a")
T.check(p.boxes[1][1]==mon and p.party[1]==other,"deposit the selected Pokémon")
press("b","down","a")
boxes("withdraw")
press("a","down","a")
T.eq(g.service.mon,mon,"boxed summary shows the stored Pokémon")
press("right","a","a","down","a","b","b")
T.check(p.boxes[1][1].moves[1]==first and p.party[1]==other,"reorder in box without withdrawing")
press("up","a","b","down","a")
T.check(not g.script,"B asks before it leaves the Boxes")
T.check(p.party[2]==mon and not p.boxes[1][1],"withdraw keeps changes")

local data=b.data
local function use(id)
  assert(Inventory.add(p,id))
  return Inventory.use(data,p,id,2)
end
mon.hp=mon.maxHp-3
local before=mon.friendship
for i,id in ipairs({45,46,47,48,49,52}) do
  T.check(use(id) and mon.evs[i]==10 and Inventory.count(p,id)==0,"vitamin "..i)
end
T.check(mon.friendship>before and mon.maxHp-mon.hp==3,"friendship and missing HP")
mon.evs[2]=99
T.check(use(46) and mon.evs[2]==100,"vitamin stops at 100")
before=mon.friendship
T.check(not use(46) and Inventory.count(p,46)==1 and mon.friendship==before,"no cost at cap")
mon.evs[2]=254
T.check(use(566) and mon.evs[2]==255,"wing can exceed 100")
T.check(not use(566) and Inventory.count(p,566)==1,"wing stops at 255")
mon.evs={10,255,200,25,10,9}
T.check(use(52) and mon.evs[6]==10,"one point left before total cap")
T.check(not use(49) and Inventory.count(p,49)==1,"510 cap preserves item")
mon.hp,mon.evs=0,nil
T.check(use(45) and mon.hp==0 and mon.maxHp==data:stat(mon,1),"HP Up cannot revive")
mon.hp=mon.maxHp
assert(Persistence.write(g,"slot1"))
local restored=assert(Persistence.read(g,"slot1"))
T.same(restored.party[2].moves,mon.moves,"move order and PP survive reload")
T.same(restored.party[2].evs,mon.evs,"EVs survive reload")

g.dexList={actions={}}
local lines,sprite
local function draw(_,text) lines[#lines+1]=text end
g.font.draw,g.small.draw=draw,draw
function b:sprite(row) sprite=row end
function g.audio:cry(id) g.cry=id end
local function entry()
  lines,sprite={},nil
  Dex.draw(g,g.dualScreen and 1 or nil)
  return table.concat(lines,"\n")
end
g.dualScreen=false
menu(3)
press("down","a")
T.check(not g.dexDetail and not g.cry,"unseen entry stays hidden")
press("up","a")
local text=entry()
T.check(g.dexDetail and sprite==495 and g.cry==495,"ordinary single LCD opens details")
T.check(text:find("001   Snivy") and text:find("Grass Snake Pokémon") and text:find("Grass\n"),"name, category and type")
T.check(text:find("2'00\"") and text:find("17.9 lbs.") and text:find("very intelligent"),"height, weight and description")
press("b")
T.check(g.mode=="dex" and not g.dexDetail and g.cursor==1,"back returns to the same entry")
press("b")
p.dexUpgrade,p.nationalDex=true,true
require("src.core.game5.Party").sight(p,{id=550,form=1})
g.dualScreen=true
menu(3)
g.cursor=550
text=entry()
T.check(sprite.id==550 and sprite.form==1 and text:find("550   Basculin"),"observed form and national number")
T.check(not text:find("Hostile Pokémon") and not text:find("Basculin get along"),"uncaught detail stays hidden")
g.cursor=585
text=entry()
T.check(sprite.id==585 and sprite.form==1 and text:find("Normal / Grass"),"owned alternate form and dual type")
press("b")

-- Focused checks: forms -> A/tap detail, legacy species-only privacy, Ready toggle,
-- form height/weight, unupgraded tap, Summary layout/status/nature/egg, Fly-last,
-- vitamin/wing messages, all 6 wings, caps, and friendship bonuses.
local View=require("src.core.game5.View")
local Party=require("src.core.game5.Party")
local Ready=require("src.core.game5.menu.Ready")

-- Single-screen forms -> A/tap opens detail for selected form (including Zen Darmanitan types).
local darm=b:mon(555,40,15,0)
assert(Storage.receive(p,darm))
Party.sight(p,{id=555,form=1})
Party.sight(p,{id=585,form=3})
p.seen["586"]=true
p.seenForms["586"]=nil
g.dualScreen=false
menu(3)
g.cursor=555
press("right")
T.eq(g.dex.page,"forms","enter forms page on single LCD")
T.eq(g.dex.form,1,"starts at first observed form")
press("right")
T.eq(g.dex.form,2,"advance to Zen Mode")
View.tap(g,128,96)
T.check(g.dexDetail,"tap on forms opens detail on single LCD")
text=entry()
T.check(sprite and sprite.id==555 and sprite.form==1,"detail uses selected Zen form sprite")
T.check(text:find("Fire / Psychic") and text:find("Zen Mode"),"form-specific types and label")
View.tap(g,128,96)
T.check(not g.dexDetail and g.dex.page=="forms" and g.dex.form==2,"tap returns to same form")
press("a")
T.check(g.dexDetail,"A on forms opens detail on single LCD")
press("b")
T.check(not g.dexDetail and g.dex.page=="forms" and g.dex.form==2,"B returns to same form")
press("b")
T.eq(g.dex.page,nil,"B returns to list from forms")

-- Legacy multi-form species-only sighting does not invent a form sprite in upper().
g.cursor=586
press("a")
T.check(g.dexDetail,"legacy species-only seen entry opens detail on single LCD")
text=entry()
T.check(sprite==nil and text:find("586   Sawsbuck"),"legacy species-only sighting invents no form sprite")
press("b")

-- Upgraded Dex Ready checkbox works via Y key and tap.
T.check(not Ready.has(p,Ready.dex),"Dex not initially on Ready list")
press("y")
T.check(Ready.has(p,Ready.dex),"Y toggles Ready in upgraded Dex")
View.tap(g,78,178)
T.check(not Ready.has(p,Ready.dex),"tap Ready box toggles Ready in upgraded Dex")

-- Form-specific height/weight (Giratina Origin Forme 487 form 1).
local giratina=b:mon(487,50,15,1)
Party.register(p,giratina)
press("b")
menu(3)
g.cursor=487
press("a")
text=entry()
T.check(text:find("22'08\"") and text:find("1433.0 lbs.") and text:find("Origin Forme"),"Origin Forme metrics")
press("b")

-- Switching to dual screen clears stranded single-screen dexDetail.
g.dexDetail=true
g.dualScreen=true
Dex.draw(g,1)
T.check(not g.dexDetail,"dual screen clears stranded dexDetail")
press("right")
T.eq(g.dex.page,"forms","forms opens on dual screen")
press("a")
T.check(not g.dexDetail and g.dex.page=="forms","A on dual forms plays cry without modal detail")
press("b","b")

-- Unupgraded single-screen tap on preview sprite opens detail, tap closes it.
p.dexUpgrade=nil
g.dualScreen=false
menu(3)
g.cursor=495
View.tap(g,50,120)
T.check(g.dexDetail,"unupgraded single-screen sprite tap opens detail")
View.tap(g,100,100)
T.check(not g.dexDetail and g.mode=="dex","tap closes unupgraded detail")
press("b")

-- Regional #000 Victini handling without National Mode, plus older non-Unova sighting access.
local savedSeen,savedCaught,savedForms,savedNat,savedUp=p.seen,p.caught,p.seenForms,p.nationalDex,p.dexUpgrade
p.seen,p.caught,p.seenForms,p.nationalDex,p.dexUpgrade={["494"]=true,["495"]=true},{["495"]=true},nil,nil,true
g.dualScreen=false
menu(3)
T.check(not g.national and g.regional[1]==494 and g.regional[2]==495,"Victini stays in Unova regional mode as #000")
press("a")
text=entry()
T.check(text:find("000   Victini") and not text:find("Victory Pokémon"),"uncaught Victini shows #000 name only")
press("b")
p.caught["494"]=true
press("a")
text=entry()
T.check(text:find("000   Victini") and text:find("Victory Pokémon") and text:find("Psychic / Fire"),"caught Victini shows #000 detail")
press("b","b")
p.seen["494"],p.caught["494"]=nil,nil
menu(3)
T.check(not g.national and g.regional[1]==495,"without Victini regional list starts at 001 Snivy")
press("b")
p.seen["25"]=true
menu(3)
T.check(g.national and g.regional[1]==1 and g.dex.entries[25]~=nil,"older non-Unova sighting remains accessible")
T.eq(p.nationalDex,nil,"older non-Unova sighting does not award nationalDex")
press("b")
p.seen,p.caught,p.seenForms,p.nationalDex,p.dexUpgrade=savedSeen,savedCaught,savedForms,savedNat,savedUp

-- Summary layout: status move Power/Accuracy "--", FNT/status, Nature, Ability detail,
-- touch paging, boxed Egg safety, and Fly-last Up shortcut.
-- Note: after the earlier PC deposit/withdraw, p.party[1]==other and p.party[2]==mon.
g.answer=false
mon.nature=3 -- Adamant
mon.status=1 -- PAR
mon.moves={{id=489,pp=17},{id=348,pp=12}} -- Coil (0 power, 0 acc), Leaf Blade
menu(1)
press("right","a")
row("SUMMARY")
local words
local quiet=function() end
g.summaryArt=setmetatable({footer={},colors=setmetatable({},{__index=function() return {r=0,g=0,b=0} end})},
  {__index=function() return quiet end})
local transform={}
function transform:setMatrix() return self end
love.math.newTransform=love.math.newTransform or function() return transform end
love.graphics.newShader=love.graphics.newShader or quiet
love.graphics.setShader=love.graphics.setShader or quiet
love.graphics.applyTransform=love.graphics.applyTransform or quiet
local function shown()
  words={}
  b.sprite=quiet
  local ready=g.service.ready
  g.service.ready=nil
  local draw=g.font.draw
  g.font.draw=function(_,text) words[#words+1]=tostring(text) end
  Summary.draw(g)
  Summary.upper(g)
  g.font.draw,b.sprite,g.service.ready=draw,nil,ready
  words=table.concat(words,"\n")
end
shown()
T.check(words:find("Adamant",1,true) and words:find("nature",1,true),"nature on the info page")
do
  local DSArt=require("src.mods.DSArt")
  local level,full,where=DSArt.level,#words,nil
  DSArt.level=function(_,place) where=place return false end
  shown()
  DSArt.level=level
  T.eq(where,"summary","a mod is asked about the level")
  T.check(#words<full,"and can hide it")
end
View.tap(g,60,178)
T.eq(g.service.page,1,"the second tab opens the moves page")
shown()
T.check(words:find("Coil",1,true) and words:find("Overgrow",1,true),"moves and Ability on the moves page")
View.tap(g,60,24)
shown()
T.check(g.service.select.index==1 and words:find("%-%-\n[^\n]*%-%-\n"),"status move uses -- for 0 power/accuracy")
Summary.drag(g,60,60)
T.eq(g.service.select.index,2,"the stylus carries the move")
g:touchreleased(1,0,0)
T.check(mon.moves[1].id==348 and mon.moves[2].id==489 and mon.moves[2].pp==17,"letting go swaps the moves")
View.tap(g,240,178)
T.check(g.service and not g.service.select,"the arrow leaves the move list")
View.tap(g,20,178)
T.eq(g.service.page,0,"the first tab returns to the info page")
View.tap(g,156,178)
T.eq(g.service.mon,other,"the up arrow shows the Pokémon before")
View.tap(g,156,178)
T.eq(g.service.mon,other,"it stops at the first Pokémon")
View.tap(g,180,178)
T.eq(g.service.mon,mon,"the down arrow shows the next Pokémon")
p.ready={}
View.tap(g,130,178)
T.eq(p.ready[1],7,"the box puts the page on the Ready list")
View.tap(g,240,178)
home()
T.eq(g.mode,"field","Back tap closes Summary")

-- Fainted status displays FNT in Summary, and boxed Egg is safe in PC Summary.
other.hp=0
p.boxes[1]={[2]={id=495,level=1,exp=0,iv=0,hp=0,maxHp=12,moves={{id=33,pp=35}},egg=true}}
boxes("withdraw")
press("right","a","down","a")
T.check(g.service.mon.egg and g.service.page==0,"boxed Egg opens its own page")
press("right")
T.eq(g.service.page,0,"an Egg has one page")
shown()
T.check(words:find("Egg Watch",1,true),"boxed Egg shows the Egg Watch")
press("b","b","b","down","a")
menu(1)
press("a")
row("SUMMARY")
T.eq(g.service.mon,other,"a fainted Pokémon has a Summary")
home()
other.hp=other.maxHp

p.badges[1]=true
mon.moves={{id=15,pp=30},{id=19,pp=15}} -- Cut + Fly
menu(1)
press("right","a")
T.eq(g.service.rows[1].label,"Cut","field moves come first")
T.eq(g.service.rows[2].label,"Fly","in the order of the moves")
T.eq(g.service.rows[3].label,"SUMMARY","then SUMMARY")
home()

-- Vitamins & Wings: authentic stat-boost message via Apps.useItem, all 6 wings, >100 vitamin rejection,
-- Pretty Wing non-usable, Egg rejection, Luxury Ball + Soothe Bell friendship bonuses.
local vitaminMon=b:mon(495,35,15)
vitaminMon.hp=0
vitaminMon.ball=11 -- Luxury Ball
vitaminMon.item=218 -- Soothe Bell
vitaminMon.friendship=70
p.party[3]=vitaminMon
assert(Inventory.add(p,45))
g:event(Apps.useItem,45,function() end)
press("right","right","a") -- slot 3 (fainted)
T.check(g.message:find("base HP") and g.message:find("rose") and not g.message:find("restored"),"HP Up uses stat-boost message even when fainted")
T.check(vitaminMon.hp==0 and vitaminMon.maxHp==data:stat(vitaminMon,1) and data:valid(vitaminMon),"fainted HP Up keeps hp=0 and valid maxHp")
-- Base gain 5 + Luxury Ball 1 = 6; Soothe Bell *1.5 = 9 -> 70 + 9 = 79
T.eq(vitaminMon.friendship,79,"Luxury Ball and Soothe Bell boost vitamin friendship")

vitaminMon.hp=vitaminMon.maxHp
vitaminMon.evs={0,0,0,0,0,0}
local wingStats={{565,1,"HP"},{566,2,"Attack"},{567,3,"Defense"},{568,5,"Sp. Atk"},{569,6,"Sp. Def"},{570,4,"Speed"}}
for _,w in ipairs(wingStats) do
  assert(Inventory.add(p,w[1]))
  local ok,msg=Inventory.use(data,p,w[1],3)
  T.check(ok and vitaminMon.evs[w[2]]==1 and msg and msg:find(w[3]),"wing "..w[1].." raises "..w[3])
end
vitaminMon.evs[2]=150
local beforeProtein=Inventory.count(p,46)
local ok,msg=Inventory.use(data,p,46,3)
T.check(not ok and not msg and vitaminMon.evs[2]==150 and Inventory.count(p,46)==beforeProtein,"vitamin rejected above 100")
T.check(not Inventory.usable(cart,571),"Pretty Wing is not usable")
local egg=b:mon(495,1,0)
egg.hp,egg.egg=0,true
p.party[4]=egg
assert(Inventory.add(p,566))
T.check(not Inventory.use(data,p,46,4) and not Inventory.use(data,p,566,4),"Egg rejects vitamins and wings")
p.party[4]=nil
-- Summary PP maximum with PP Up / PP Max, plus reordering preserves pp and ppUps in Party and PC.
mon.moves={{id=21,pp=2},{id=348,pp=12}} -- Slam (base 20 PP), Leaf Blade (base 15 PP)
assert(Inventory.add(p,51))
T.check(Inventory.use(data,p,51,2,1),"PP Up boosts Slam")
T.check(mon.moves[1].ppUps==1 and mon.moves[1].pp==6 and data:pp(mon.moves[1])==24,"PP Up increases current and max PP")
assert(Inventory.add(p,53))
T.check(Inventory.use(data,p,53,2,2),"PP Max boosts Leaf Blade")
T.check(mon.moves[2].ppUps==3 and mon.moves[2].pp==21 and data:pp(mon.moves[2])==24,"PP Max raises max PP to +60%")
g.answer=true
menu(1)
press("right","a")
row("SUMMARY")
press("right")
shown()
T.check(words:find("6\n/\n24",1,true) and words:find("21\n/\n24",1,true),"Summary shows PP-Up boosted max PP")
press("a","a","down","a","b","b")
home()
T.check(mon.moves[1].id==348 and mon.moves[1].pp==21 and mon.moves[1].ppUps==3,"party reorder preserves PP Max slot")
T.check(mon.moves[2].id==21 and mon.moves[2].pp==6 and mon.moves[2].ppUps==1,"party reorder preserves PP Up slot")
p.boxes[1]={}
assert(Storage.move(p,0,2,1,1))
boxes("withdraw")
press("a","down","a","right")
shown()
T.check(words:find("21\n/\n24",1,true) and words:find("6\n/\n24",1,true),"boxed Summary shows PP-Up boosted max PP")
press("a","a","down","a","b","b")
T.check(p.boxes[1][1].moves[1].id==21 and p.boxes[1][1].moves[1].ppUps==1,"box reorder preserves PP Up slot")
press("up","a","b","down","a")
T.check(p.party[#p.party]==mon,"withdrawn mon keeps PP Up order")
assert(Persistence.write(g,"slot2"))
local reloaded=assert(Persistence.read(g,"slot2"))
T.same(reloaded.party[#reloaded.party].moves,mon.moves,"reordered PP Up moves survive reload")
g.answer=false

mon.moves={{id=15,pp=30},{id=33,pp=35},{id=45,pp=40},{id=75,pp=25}}
local answer
g:event(function() answer={Summary.pick(g,mon,348)} end)
press("up")
T.eq(g.service.select.index,4,"the new move sits below the old four")
press("up","up","up","a")
T.check(g.service.warned and not g.service.asking,"an HM move can't be picked")
press("down","a")
T.check(g.service.asking and g.service.select.picked==2,"FORGET asks once more")
press("b")
T.check(not g.service.asking and g.service.select.index==2,"B goes back to the moves")
press("a","a")
T.check(answer[1]==2 and not g.script,"the picked slot comes back")
g:event(function() answer={Summary.pick(g,mon,348)} end)
press("a")
T.eq(answer[1],nil,"picking the new move keeps the old ones")

T.finish()
