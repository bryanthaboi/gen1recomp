-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/language_test.lua
-- Lt. Surge's Pikachu comes from France: experience, shiny Eggs, and the
-- French pages of the Pokédex.
local T=require("tests.harness").suite("HeartGold languages")
local Screens=require("tests.gen4.support.screens")
local Language=require("src.core.game4.dex.Language")
local Seen=require("src.core.game4.dex.Seen")
local run,press,tap=Screens.run,Screens.press,Screens.tap

-- ------- what is noted
do
  local p={}
  Seen.catch(p,{species=25,gender=0})
  T.check(p.dexLanguages==nil and not Language.any(p),"nothing of an English one")
  Seen.catch(p,{species=25,gender=0,language=3})
  Seen.catch(p,{species=25,gender=0,language=3})
  Seen.catch(p,{species=26,gender=0,language=5})
  T.same(p.dexLanguages,{["25"]={2},["26"]={3}},"French is 2 and German 3")
  T.eq(Language.turn(p,25,1,1),2,"from English to French")
  T.eq(Language.turn(p,25,2,1),1,"and round to English")
  T.eq(Language.turn(p,26,1,-1),3,"backwards past Japanese and Spanish")
  T.eq(Language.turn(p,16,1,1),1,"another species has only English")
end

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Dialogue=require("src.core.game4.Dialogue")
local Loan=require("src.core.game4.field.Loan")
local Evolution=require("src.core.game4.Evolution")
local SaveCheck=require("src.core.game4.SaveCheck")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local Shiny=require("src.core.game4.battle.Shiny")
local DayCare=require("src.core.game4.field.DayCare")
local route33=require("tests.gen4.support.route33_save")
local words=Dialogue.new(cart)

-- ------- the trade
local pikachu=Loan.record(cart,words,10,20)
T.same({pikachu.species,pikachu.language},{25,3},"the Pikachu is French")
for index=0,12 do
  if index~=10 then T.eq(Loan.record(cart,words,index,20).language,nil,"trade "..index.." is English") end
end

-- An adventure from before: the Pikachu is a Raichu now, and another in a Box.
do
  local p=route33(0,155)
  local old=Loan.record(cart,words,10,20)
  old.language,old.species=nil,26
  local twin={species=25,level=9,moves={33},pid=old.pid,otId=1,ot="X"}
  Roster.store(twin,Roster.mon(cart,twin))
  p.party={{species=155,isStarter=true,level=18},old}
  p.box={twin}
  SaveCheck.prepare(cart,p)
  T.same({p.party[1].language,p.party[2].language,p.box[1].language},{nil,3},"only the traded one is known again")
  T.check(Language.has(p,25,2) and Language.has(p,26,2),"with the pages for both")
  T.same({SaveCheck.check(cart,p)},{true},"and can be saved")
  p.party[2].language=9
  T.eq(SaveCheck.check(cart,p),nil,"there is no language 9")
end

-- It learns French as a Raichu, too.
do
  local p={party={},caught={},seen={}}
  Evolution.register(p,26,pikachu)
  T.same(p.dexLanguages,{["26"]={2}},"an evolution brings its page")
end

-- ------- experience
do
  local Battle=require("src.core.game4.battle.Battle")
  local function gain(language,otId)
    local mon={species=143,level=50,moves={33},pid=0,friendship=100,pp={},ot=otId==1 and "Ethan" or "Marc",otId=otId,language=language}
    Roster.store(mon,Roster.mon(cart,mon))
    local p={name="Ethan",trainerId=1,map=33,money=0,settings={2,1,0},party={mon},box={},seen={},caught={},
      inventory={},flags={},badges=0,badgeSet={}}
    local before=mon.experience
    local b=Battle.new(cart,p,16,20)
    b.participants={true}
    b.foe.hp=0
    local over
    b:_countOut({side=2,slot=1,mon=b.foe},function() b:_reward(function() over=true end,true) end)
    for _=1,400 do if over then break end;b:update(1) end
    return mon.experience-before,math.floor(b.foe.yield*b.foe.level/7)
  end
  local got,worth=gain(3,2)
  T.eq(got,math.floor(worth*170/100),"1.7 times")
  T.eq(gain(nil,2),math.floor(worth*150/100),"1.5 for an English one of another Trainer")
  T.eq(gain(3,1),worth,"and nothing extra for one's own")
end

-- ------- Eggs
do
  local bit=require("bit")
  local function next32(pid) -- PRandom, with whole numbers of 64 bits
    return tonumber((require("ffi").new("uint64_t",pid)*1812433253ULL+1)%4294967296ULL)
  end
  local function egg(pid,language,id)
    local p=route33(0,155)
    p.trainerId=id or 1
    p.party={{species=155,isStarter=true,level=18}}
    p.daycare={egg=pid,mons={{species=25,level=20,moves={84},pid=1,gender=0,language=language},
      {species=25,level=20,moves={84},pid=255,gender=1}}}
    Roster.prepare(cart,p)
    return DayCare.give(cart,p).pid
  end
  T.eq(egg(123456789),123456789,"parents from one country leave the personality")
  local want,shiny=0,nil
  local chain={}
  local at=123456789
  for i=1,4 do at=next32(at);chain[i]=at end
  T.eq(egg(123456789,3),chain[4],"four more from two countries")
  -- An Egg whose second roll has the other colors for this Trainer.
  for pid=1,60000 do
    local a=next32(pid)
    local b=next32(a)
    if not Shiny.check(7,pid) and not Shiny.check(7,a) and Shiny.check(7,b) then want,shiny=pid,b break end
  end
  T.check(shiny,"there is one")
  T.eq(egg(want,3,7),shiny,"it stops at the one with other colors")
  T.check(bit.bxor(0,1)==1,"bits")
  for pid=1,60000 do if Shiny.check(7,pid) then want=pid break end end
  T.eq(egg(want,3,7),want,"and does not touch an Egg that has them")
end

-- ------- the pages
love=Screens.love()
local Dex=require("src.core.game4.Dex")
local Font=require("src.core.game4.Font")
local shown={}
local draw=Font.draw
Font.draw=function(self,text,...) shown[#shown+1]=text return draw(self,text,...) end
local heard={}
local function open(dual,also)
  local p={name="ETHAN",sprite=0,trainerId=1,flags={},party={},seen={},caught={},settings={1,0,0,0,0,0},map=60,x=1,z=1}
  Seen.catch(p,{species=16,gender=0})
  Seen.catch(p,{species=25,gender=0,language=3})
  if also then Seen.catch(p,{species=25,gender=0,language=7}) end
  p.nationalDex=true
  Dex.resume=nil
  local dex=Dex.new(cart,p,function() end)
  dex.audio={effect=function(_,id) heard[#heard+1]=id end,cry=function() end,fadeMusic=function() end}
  dex.game={dualScreen=dual,screen=function() end}
  run(dex,120)
  press(dex,"z",120)
  for _=1,30 do
    if dex.entries[dex.first*15+dex.cursor+1]==25 then break end
    press(dex,"right",10)
  end
  heard={}
  return dex
end
local function lines(dex)
  shown={}
  dex:draw()
  local out={}
  for _,line in ipairs(shown) do out[line]=true end
  return out
end
local names={french="Pokémon Souris",english="Mouse Pokémon"}
T.eq(words:message(824,25,nil,true),names.french,"the letters of other languages can be read")
T.check(words:message(806,25,nil,true),"and the whole description")
local dex=open(true)
T.eq(dex.entries[dex.first*15+dex.cursor+1],25,"on Pikachu")
T.check(lines(dex)["EN Pokédex"]==nil and lines(dex)["HT"],"it opens in English")
press(dex,"select",10)
T.eq(dex.language,2,"Select changes to French")
T.same(heard,{Dex.move},"with a sound")
local page=lines(dex)
for _,line in ipairs({"FR Pokédex",names.french,words:message(806,25,nil,true)}) do T.check(page[line],"the French page has "..line) end
T.check(page["Mouse Pokémon"],"under the English header")
T.check(not page["HT"],"in the place of the measures")
press(dex,"left",10)
press(dex,"right",10)
T.eq(dex.language,1,"a species without it turns back to English")
tap(dex,176,136,10)
T.eq(dex.language,2,"the arrow on the right")
tap(dex,64,136,10)
T.eq(dex.language,1,"and the one on the left")
dex=open(true,true)
tap(dex,64,136,10)
T.eq(dex.language,5,"left of English is Spanish")
tap(dex,64,136,10)
T.eq(dex.language,2,"then French")
-- One screen: Select shows the entry, its languages, and then the list.
dex=open(false)
press(dex,"select",10)
T.same({dex.view,dex.language},{1,1},"the entry")
press(dex,"select",10)
T.same({dex.view,dex.language},{1,2},"in French")
press(dex,"select",10)
T.same({dex.view,dex.language},{2,1},"and back")
tap(dex,176,136,10)
T.same({dex.view,dex.language},{2,2},"the arrows work there as well")
-- What a search finds has the same pages.
dex=open(true)
press(dex,"y",120)
press(dex,"z",10)
dex:draw()
Font.draw=draw
T.finish()
