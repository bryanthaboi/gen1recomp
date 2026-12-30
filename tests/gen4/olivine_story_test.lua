-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/olivine_story_test.lua
-- Routes 38 and 39, Olivine City, the Lighthouse and the Gym with the real
-- maps, scripts and messages. TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Olivine story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local Maps=require("src.core.game4.Maps")
local World=require("src.core.game4.World")
local Inventory=require("src.core.game4.Inventory")
local Stage=require("src.core.game4.field.Stage")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq
local potion,tm,oran=464,350,155
local jasmine,light=0x40A5,"2410"

-- Morty beaten and the beasts loose: the way west of Ecruteak is free.
local order
local function start(sprite,starter)
  local p=goldenrod(sprite,starter)
  Profile.giveBadge(p,2)
  Profile.giveBadge(p,3)
  for _,id in ipairs({0x85,0x89,0x8A,0x1C2,0x318,0x247}) do p.flags[tostring(id)]=true end
  p.vars[tostring(0x410A)],p.vars[tostring(0x4079)],p.vars[tostring(0x4134)]=2,2,1
  p.map,p.x,p.z,p.dir=78,376,185,"down"
  order={}
  return Run.new(cart,p,{onMessage=function(s,b,i)
    order[#order+1]=b.."/"..i
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id)) end
  end})
end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
local function said(...) return table.concat(order," ",...) end

-- Plays what play does tick by tick and calls each with the number of the tick.
local function watch(r,each,play)
  local update,n=r.ev.update,0
  r.dt=1/30
  r.ev.update=function(...)
    local done=update(...)
    each(n)
    n=n+1
    return done
  end
  play()
  r.dt,r.ev.update=nil,nil
  return n
end

-- 1. On foot from Ecruteak to Olivine: Routes 38 and 39 and the rival, who
-- comes out of the Gym in whichever of the five rows the player arrives.
do
  local r=start(0,155)
  r:walk(42,340,169)
  r:walk(43,275,180)
  saved(r,"Route 39")
  r:walk(43,278,172)
  check(r:var(0x408F)==1 and r.p.contacts["24"],"Baoba gives his number")
  saved(r,"after Baoba")
  r:walk(77,273,240)
  eq(r:var(0x4078),0,"the rival waits")
  for z=239,243 do
    r:go(77,273,z,"left")
    order={}
    r.p.dir="left"
    r:press("left")
    check(said()=="604/0" and r:var(0x4078)==1 and not r:shown(3),"the rival passes in row "..z)
    if z<243 then r.p.vars[tostring(0x4078)]=0 end
  end
  saved(r,"after the rival")
  r:walk(226,8,14)
  check(r.p.spawn==7,"the Pokémon Center is the next place to wake up")
  saved(r,"in the Pokémon Center")
  r.lose[33]=true
  r:go(138,6,6,"up")
  check(not r:shown(0),"Jasmine isn't in the Gym")
  eq(r.battles[33],nil,"so nobody fights there")
end

-- 2. The Lighthouse on foot, the fall and the lift, for every starter.
for _,who in ipairs({{0,155},{97,152},{0,158}}) do
  local r=start(who[1],who[2])
  for id=20,740 do r.p.trainers[tostring(id)]=true end
  r.p.vars[tostring(0x4078)]=1
  r:go(77,301,264,"up")
  r:press("up")
  eq(r.p.map,115,"into the Lighthouse")
  local lift=World.new(cart)
  -- The hole on the fourth floor. A fall is black, then out of the sky.
  r:go(223,15,9,"right")
  check(not (r:at(223,16,9)),"beside the hole")
  local quake,hidden,landed=0,false,nil
  watch(r,function(n)
    if r.p.map==221 then
      if r.w.quake then quake,landed=quake+1,landed or n end
      hidden=hidden or r.p.hidden
    end
  end,function() r:press("right") end)
  check(r:at(221,15,3) and r.p.dir=="down","the fall ends outside, on 15,3")
  check(hidden and not r.p.hidden and quake>0,"nobody is there until the player lands and the picture shakes")
  check(r:var(0x40A7)==0 and r.sounds[2180] and r.sounds[1606],"with both sounds")
  saved(r,"outside on the third floor")
  r:walk(222,8,17)
  -- Up to Jasmine, whose door is shut from both sides.
  r:go(225,8,14,"up")
  local shut=r.w:object(225,4)
  check(shut.unseen and not shut.hidden,"someone invisible stands behind the door")
  check(not r:press("up"),"the door is closed")
  r.w:object(225,0).hidden=true
  check(not r.w:step(225,8,13,"up",155),"and so is the way behind it")
  r:go(224,10,9,"up")
  r:go(225,8,9,"up")
  check(not r.w:step(225,8,11,"down",155) and not r:reaches(225,8,4),"no way out of the room but the stairs")
  order={}
  r:walk(225,7,9,"up")
  eq(said(),"94/0","Jasmine asks for medicine")
  check(r:var(jasmine)==1 and r:flag(472) and not r:shown(0) and not r:shown(4),"and opens the door")
  check(r.sounds[1539],"with the sound of a door")
  saved(r,"after the first talk")
  check(r:at(225,8,9),"stepping aside for her")
  order={}
  r:walk(225,7,9,"up")
  eq(said(),"94/1","she waits")
  order={}
  r:walk(225,8,9,"up")
  eq(said(),"94/10 94/11","Ampharos is ill")
  check(not r.game.scene.lighting,"no scene in this test")

  -- The lift, down and up again.
  local boxes={}
  local function ride(map,x,z,to,first,last)
    r:walk(map,x,z)
    order,r.sounds={},{}
    local lights,ticks={},nil
    ticks=watch(r,function()
      local now=r.w.playing
      if now and lights[#lights]~=now.tick then lights[#lights+1],lights.clip=now.tick,now.clip end
    end,function() r:press("up") end)
    eq(r.p.map,446,"into the lift")
    check(r:at(446,3,4) and r.p.dir=="down","two steps in, facing the door")
    eq(said(),"95/"..first.." 95/"..last,"what the lift says")
    check(#lights==150 and lights.clip==first+1 and not r.w.playing,"five turns of the lights ("..#lights..")")
    check(r.sounds[1553] and r.sounds[1521],"its motor and its bell")
    saved(r,"inside the lift to "..to)
    check(r:var(0x4125)==1,"it doesn't leave again")
    r:walk(446,3,5)
    r:press("down")
    check(r.p.map==446 or r.p.map==to,"the door")
    if r.p.map==446 then r:press("down") end
    eq(r.p.map,to,"and out on the other floor")
    saved(r,"out of the lift")
  end
  ride(225,8,5,115,1,3)
  check(r:at(115,8,5),"in front of the lift on 1F")
  r:walk(77,301,264)
  r:walk(115,8,5)
  ride(115,8,5,225,0,2)
  check(r:at(225,8,5),"in front of the lift at the top")

  -- The medicine from Cianwood, which this test puts into the Bag.
  eq(Inventory.name(cart,potion),"SecretPotion","the medicine")
  r.p.inventory[tostring(potion)]=1
  r.p.flags[tostring(0xB9)]=true
  local lighting={}
  r.game.scene.lighting=lighting
  r:go(225,7,9)
  check(lighting.lit==false,"the dim light")
  r.refuse["225:1"]=true
  r.p.dir="up"
  order={}
  r:talk("up")
  eq(said(),"94/2 94/8 94/9","no medicine yet")
  check(r:count(potion)==1 and r:var(jasmine)==1 and not lighting.lit,"nothing changes")
  r.refuse={}
  order={}
  local pitches,beams,out,back,white,lit={},0,nil,nil,0,nil
  local effect=r.game.audio.effect
  function r.game.audio.effect(self,id,pitch)
    if id==2187 then pitches[#pitches+1]=("%.3f"):format(pitch) end
    return effect(self,id,pitch)
  end
  watch(r,function(n)
    beams=beams+(r.w.beam and 1 or 0)
    local shade=r.game.shade
    if shade and shade.white then
      if shade.out then out=out or n;white=n-out elseif not back then back=n end
    end
    if lighting.lit and not lit then lit=n end
  end,function() r:talk("up") end)
  r.game.audio.effect=effect
  eq(said(),"94/2 94/3 94/4 94/5 94/6 94/7","the medicine helps")
  eq(table.concat(pitches," "),"1.000 1.000 1.000 1.059 1.122 1.189","six rays, the last three higher and higher")
  eq(beams,138,"rays drawn until the picture is white")
  check(out and back and back-out==109 and lit==back,"white for two seconds, then the brighter light")
  check(r:count(potion)==0 and r:var(jasmine)==2 and r:var(0x410E)==1,"the medicine is gone")
  check(r:flag(light) and r:flag(0x1D7) and not r:shown(1) and not r:flag(473),"Jasmine goes back to her Gym")
  saved(r,"after the light")
  check(r.w.beam==nil and r.game.shade==nil and lighting.lit,"and it stays light")
  order={}
  r:walk(225,8,9,"up")
  eq(said(),"94/12","Ampharos is well")
  lighting.lit=nil
  r:go(225,8,9)
  check(lighting.lit,"also on the next visit")

  -- A save from before invisible people were told apart has one hidden.
  local someone=r.w:object(225,2)
  someone.hidden=true
  Stage.command({p=r.p,game=r.game,get=function(_,x) return x end,actor=function() return someone end},374,2)
  check(r:shown(2),"op 374 brings that one back")

  -- Baoba calls once the player is back in the city.
  r.p.vars[tostring(0x4078)]=1
  r:go(115,8,16,"down")
  order={}
  r:press("down")
  if r.p.map==115 then r:press("down") end
  check(r.p.map==77 and r:var(jasmine)==3 and r:var(0x4057)==1 and r:flag(0xF5) and r:flag(0x249),"Baoba calls")
  -- What he says comes with a line in Commands.lua's phone().
  check(said()=="" or said()==(who[1]==97 and "667/3" or "667/2"),"about the Safari Zone")
  saved(r,"after the call")
  r:walk(226,8,14)
  r.lose[33]=true
  r:go(138,6,6)
  r:talk("up")
  check(r.blackouts==1 and r:at(226,8,13),"a lost battle ends in Olivine's Pokémon Center")
end

-- 3. The Gym: closed for as long as Jasmine is at the top of the Lighthouse,
-- then two guests who leave one after the other, the Badge and TM23.
for _,badges in ipairs({1,2}) do
  local r=start(97,158)
  r:go(138,6,26,"up")
  check(not r:shown(0) and not r:shown(1) and not r:shown(2),"nobody but the guide in the Gym")
  -- What the scene in the Light Room leaves behind.
  local p=r.p
  p.vars[tostring(jasmine)],p.vars[tostring(0x410E)],p.vars[tostring(0x4078)]=3,1,1
  p.vars[tostring(0x4134)]=badges
  for id,on in pairs({[473]=false,[476]=false,[477]=false,[471]=true,[472]=true,[2410]=true}) do p.flags[tostring(id)]=on end
  r:go(138,6,26,"up")
  check(r:shown(0) and r:shown(1) and r:shown(2),"Jasmine and two guests are there")
  order={}
  r:walk(138,6,22,nil,false)
  eq(r:var(0x410E),2,"the first guest lets the player by")
  r:walk(138,6,14)
  eq(r:var(0x410E),3,"and the second")
  saved(r,"in the Gym")
  r.lose[33]=true
  r:walk(138,6,6,"up")
  check(r.blackouts==1 and not Profile.hasBadge(r.p,5) and r.p.map~=138,"a loss to Jasmine")
  r.lose={}
  r:go(138,6,6)
  order={}
  r:talk("up")
  check(said():find("^606/0 606/1 606/2 606/3") and said():find("606/5"),"the order of what she says: "..said())
  check(Profile.hasBadge(r.p,5) and r.p.badges==5 and r:count(tm)==1 and r:flag(0xC2),"Mineral Badge and TM23")
  eq(r:var(0x4134),badges+1,"one more Badge towards the Radio Tower")
  eq(r:var(0x4077),badges==2 and 1 or 0,"which is taken over after three")
  saved(r,"Mineral Badge")
  r:talk("up")
  check(r.battles[33]==2 and r:count(tm)==1 and r.p.badges==5,"nothing twice")
end

-- 4. The farm, the houses, the other fight in the Pokémon Center.
do
  local r=start(0,152)
  local p=r.p
  for id=20,740 do p.trainers[tostring(id)]=true end
  p.vars[tostring(0x4078)],p.vars[tostring(0x408F)]=1,1
  r:go(214,6,5,"up")
  check(r:flag(0xA8) and said():find("397/0"),"the farmer worries about Miltank")
  p.inventory[tostring(oran)]=7
  r:go(215,7,6)
  for i=1,7 do
    r:talk("up")
    eq(r:count(oran),7-i,"Oran Berry "..i)
  end
  check(r:flag(0xAA),"Miltank is well")
  saved(r,"in the stable")
  p=r.p
  p.money=7000
  function r.choose(_,list) return #list.items==3 and 2 end
  r:go(214,6,5,"up")
  check(r:count(33)==12 and p.money==1000,"a dozen Moomoo Milk: "..r:count(33).." "..p.money)
  r.choose=nil
  r:go(214,8,5,"right")
  check(r:count(410)==1,"TM83")
  r:go(230,5,6,"up")
  check(r:count(446)==1,"the Good Rod")
  r:go(231,6,6)
  check(not r:shown(3) and not r:shown(4),"neither Cameron nor Jasmine is in the café")
  -- She only fights when asked to, which the original remembers as beaten.
  p.trainers={}
  r:go(226,12,13)
  r.refuse["226:5"]=true
  r:talk("up")
  eq(next(r.battles),nil,"no fight without a yes")
  r.refuse={}
  r:talk("up")
  check(next(r.battles)~=nil and next(p.trainers)~=nil,"the Beauty in the Pokémon Center")
  saved(r,"after the Beauty")
end
T.finish()
