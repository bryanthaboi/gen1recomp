-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/forms_test.lua
-- Pokémon with forms: their stats, abilities and pictures, what changes them
-- in the field and in battle, and the room with the five machines.
local T=require("tests.harness").suite("HeartGold forms")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish() return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Maps=require("src.core.game4.Maps")
Maps[403]=Maps.all[403] -- opened for this test only
local Forms=require("src.core.game4.Forms")
local FormChange=require("src.core.game4.FormChange")
local Portrait=require("src.core.game4.battle.Portrait")
local Roster=require("src.core.game4.battle.Roster")
local Animation=require("src.core.game4.battle.Animation")
local MotionView=require("src.core.game4.battle.MotionView")

local function record(species,fields)
  local r={species=species,level=50,pid=100,gender=0,ivs={31,31,31,31,31,31},moves={33},ot="ETHAN",otId=1}
  for key,value in pairs(fields or {}) do r[key]=value end
  return r
end
local function mon(species,fields) return Roster.mon(cart,record(species,fields)) end

-- ------- every form has its data, pictures and icons
local all=0
for species,count in pairs(Forms.counts) do
  for form=0,count-1 do
    all=all+1
    local look=Forms.look(species,form)
    if species~=494 then
      T.check(#Forms.personal(cart,{species=species,form=form})>=44,species.."/"..form.." has data")
      for _,back in ipairs({false,true}) do
        T.eq(#Portrait.decode(cart,look,back,false),25600,species.."/"..form.." has a picture")
        T.eq(#Portrait.decode(cart,look,back,false,nil,nil,true),25600,"and a shiny one")
        T.check(Portrait.lift(cart,look,back,false)<80,"at its height")
      end
    end
    local icon=Forms.icon(species,form,true)
    T.check(#cart:member("a/0/2/0",icon)>1000,species.."/"..form.." has an icon")
  end
end
T.eq(all,2+28+4+4+3+3+2+2+2+6+2+2+18+2,"all of them")
local seen={}
for form=0,3 do seen[Portrait.decode(cart,Forms.look(386,form),false)]=true end
local kinds=0 for _ in pairs(seen) do kinds=kinds+1 end
T.eq(kinds,4,"four Deoxys that look different")

-- The numbers of the games, at level 50 with perfect values and no nature.
local function stats(species,form)
  local m=mon(species,{form=form>0 and form or nil})
  return {m.maxHp,m.attack,m.defense,m.speed,m.specialAttack,m.specialDefense}
end
T.same(stats(386,0),{125,170,70,170,170,70},"Deoxys")
T.same(stats(386,1),{125,200,40,170,200,40},"Attack Forme")
T.same(stats(386,2),{125,90,180,110,90,180},"Defense Forme")
T.same(stats(386,3),{125,115,110,200,115,110},"Speed Forme")
T.same(stats(487,1),{225,140,120,110,140,120},"Giratina's Origin Forme")
T.same(stats(492,1),{175,123,95,147,140,95},"Shaymin in the sky")
T.same(stats(479,3),{125,85,127,106,125,127},"a Rotom in its machine")
T.same({mon(413,{form=1}).primary,mon(413,{form=1}).secondary},{6,4},"Wormadam in sand is of the Ground type")
T.same({mon(413,{form=2}).primary,mon(413,{form=2}).secondary},{6,8},"in trash of the Steel type")
T.eq(mon(487,{form=1}).ability,26,"Origin Giratina levitates")
T.eq(mon(492,{form=1}).ability,32,"and Shaymin has Serene Grace")

-- ------- what is held
local arceus=record(493)
for form,item in pairs({[10]=298,[17]=312,[0]=1}) do
  arceus.item=item
  Forms.held(cart,arceus)
  T.eq(arceus.form or 0,form==0 and 0 or arceus.form,"a plate")
  T.eq(mon(493,{item=item}).primary,form==0 and 0 or arceus.form,"gives Arceus its type")
end
T.eq(Forms.plate(cart,298),10,"the Flame Plate is the first")
local dragon=record(487,{item=112})
Roster.prepare(cart,{party={dragon},box={}})
T.eq(Forms.held(cart,dragon),1,"the Griseous Orb changes Giratina")
T.eq(dragon.form,1,"for good")
dragon.item=nil
T.eq(Forms.held(cart,dragon),0,"until it is taken away")
T.eq(dragon.form,nil,"again")

-- ------- the Gracidea, and the night
local day,night={hour=12,min=0},{hour=20,min=3}
local flower=record(492,{fateful=true,hp=100,maxHp=175})
T.check(Forms.blooms(flower,day),"a Shaymin from an event blooms")
T.check(not Forms.blooms(flower,night),"by day")
T.check(not Forms.blooms(record(492,{hp=100}),day),"no other one")
flower.status="freeze"
T.check(not Forms.blooms(flower,day),"and not when frozen")
flower.status=nil
Forms.set(cart,flower,1)
local party={party={flower},box={}}
T.check(not Forms.night(cart,party,1,day),"it flies through the day")
T.check(not Forms.night(cart,party,1,night),"a change is not missed or repeated")
T.check(Forms.night(cart,party,5,night),"and folds up at eight")
T.eq(flower.form,nil,"to a hedgehog")

-- ------- cloaks
for ground,form in pairs({[2]=0,[4]=1,[5]=1,[9]=2,[0]=1}) do
  local burmy=record(412)
  Forms.cloak(burmy,ground)
  T.eq(burmy.form or 0,form,"the cloak from ground "..ground)
end
local egg=record(412,{egg=true})
Forms.cloak(egg,9)
T.eq(egg.form,nil,"an Egg has none")

-- ------- in battle
local Bout=require("tests.gen4.support.bout")(cart)
local function around(species,weather,fields)
  local row=fields or {}
  local b,l=Bout.battle({row,{ability=0},weather=weather})
  l[1].species=species
  return b,l[1],l[2]
end
local cherrim,own
own,cherrim=around(421,"sun")
Bout.enter(own)
T.eq(Forms.of(cherrim),1,"Cherrim blooms in the sun")
own.weather=nil
Bout.enter(own)
T.eq(Forms.of(cherrim),0,"and closes after it")
T.eq(cherrim.form,nil,"nothing of it stays")
local b,m=around(493,nil,{ability=121,item=298})
Bout.enter(b)
T.eq(Forms.of(m),10,"Arceus looks like its plate")
b,m=around(487,nil,{form=1,ability=26})
m.form=1
Bout.enter(b)
T.eq(Forms.of(m),0,"Giratina without its orb")
T.eq(m.ability,46,"has Pressure again")
b,m=around(487,nil,{form=1,ability=26,item=112})
m.form=1
Bout.enter(b)
T.eq(Forms.of(m),1,"with it it stays")
b,m=around(492,nil,{form=1,ability=32})
m.form,m.status=1,"freeze"
b.player.party[1].form=1
Bout.enter(b)
T.eq(Forms.of(m),0,"a frozen Shaymin folds up")
T.eq(b.player.party[1].form,nil,"after the battle too")
T.same({m.primary,m.secondary,m.ability},{12,12,30},"with type and ability")

-- What is seen of it: blocks grow, the picture changes, and then it is told.
b,m=around(421,"sun")
local heard={}
b.audio={effect=function(_,id) heard[#heard+1]=id end,cry=function() end,stopEffect=function() end,
  effectPlaying=function() return false end}
b.animated=true
b.time=b.time or 0

T.check(b:_settle(function() end),"something happens")
T.check(b.anim and b.anim.morph,"a change")
T.eq(b.message,"","before a word is said")
T.eq((Animation.look(b,m)),421,"it still looks the old way")
local most=0
for _=1,400 do
  local blocks=select(2,Animation.look(b,m))
  if blocks>most then most=blocks end
  if blocks>0 then T.check(MotionView.pose(b,m),"it is there all along") end
  if not b.anim then break end
  Animation.advance(b,1/30)
end
T.eq(most,8,"blocks of 16 dots")
T.eq((Animation.look(b,m)),10421,"it has changed")
T.same(heard,{1980,1984},"with two sounds")
local pixels=Portrait.decode(cart,10421,false,false)
local coarse=Portrait.blocks(pixels,16)
T.eq(#coarse,#pixels,"a picture in blocks")
T.eq(coarse:sub(4*(80*17+18)+1,4*(80*17+18)+4),pixels:sub(4*(80*16+16)+1,4*(80*16+16)+4),"of its own dots")
T.eq(Portrait.blocks(pixels,1),pixels,"none is the same picture")

-- After the battle: only those who were out, and not in the Frontier.
for _,frontier in ipairs({false,true}) do
  local fight=Bout.battle({{},{}})
  local p=fight.player
  p.party[1].species,p.party[2].species=412,412
  fight.terrain=9
  fight.frontier=frontier or nil
  Bout.enter(fight)
  fight.fielded={[p.party[1]]=true}
  fight.phase,fight.anim,fight.printer,fight.resume="result",nil,nil,nil
  fight:_advance()
  T.eq(p.party[1].form,not frontier and 2 or nil,"the one that fought")
  T.eq(p.party[2].form,nil,"the one that didn't")
end

-- Caught as it is.
local home={party={},box={},seen={},caught={}}
local shell=mon(422,{form=1})
shell.ivs={1,2,3,4,5,6}
T.eq(Roster.catch(home,shell,4).form,1,"an eastern Shellos stays one")
local cast=mon(351)
cast.volatile.shape=2
T.eq(Roster.catch(home,cast,4).form,nil,"a Castform in the rain is an ordinary one")

-- ------- the room behind the lift
local Run=require("tests.gen4.support.field_run")
local p=require("tests.gen4.support.goldenrod_save")(0,155)
p.map,p.x,p.z,p.dir=403,7,3,"down"
p.party={p.party[1],record(479,{moves={84,86,109}})}
Roster.prepare(cart,p)
local run=Run.new(cart,p)
local places={{4,315},{10,56},{8,59},{6,403},{12,437}} -- heat, wash, frost, fan, mow
local rotom=p.party[2]
for form,place in ipairs(places) do
  -- With one in a machine a list comes first: into this one.
  run.choose=function() return 1 end
  T.check(run:walk(403,place[1],7,"up"),"talks to machine "..form)
  T.eq(rotom.form,form,"Rotom slips into machine "..form)
  local has={}
  for _,id in ipairs(rotom.moves) do has[id]=true end
  T.check(has[place[2]],"and learns its move")
  for i,other in ipairs(places) do T.eq(has[other[2]] or false,i==form,"no other one's") end
  T.eq(run.p.map,403,"in the same room")
end
-- The second entry lets it out.
run.choose=function() return 2 end
T.check(run:walk(403,4,7,"up"),"back to the first")
T.eq(rotom.form,nil,"out it comes")
T.eq(#rotom.moves,3,"without the move")
T.check(run:walk(403,11,8,"down"),"the notebook")
T.eq(require("src.core.game4.Profile").refusal(run.w,run.p),nil,"the room can be saved")

T.finish()
