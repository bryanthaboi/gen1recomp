-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/radio_field_test.lua
-- The radio goes on when the Pokégear closes. What ends it in the field and
-- what doesn't, from the dial to Snorlax, and the music of Cerulean Gym on
-- the water. Without a sound device, as for somebody who has the sound off.
local T=require("tests.harness").suite("HeartGold radio in the field")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="fuchsia" or Maps.region[id]=="cerulean" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Audio=require("src.core.game4.Audio")
local Gear=require("src.core.game4.Gear")
local Strip=require("tests.gen4.support.gear")
local Index=require("src.core.game4.field.ops.Index")
local Run=require("tests.gen4.support.field_run")
local Travel=require("src.core.game4.field.Travel")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq=T.check,T.eq
local FLUTE,MARCH=1102,1100

local function field(map,x,z,dir,more)
  local p=goldenrod(0,155)
  p.map,p.x,p.z,p.dir,p.radioCard,p.mapCard=map,x,z,dir,true,true
  p.flags["280"],p.flags["287"],p.flags["609"]=true,true,false
  for k,v in pairs(more or {}) do p[k]=v end
  local r=Run.new(cart,p)
  local audio=Audio.new(cart,{})
  r.game.audio,r.asked=audio,{}
  local play=audio.play
  function audio.play(self,id,...) r.asked[#r.asked+1]=type(id)=="number" and id<1000 and self.override or id;return play(self,id,...) end
  return r
end
local function listen(r,x,y)
  local gear=Gear.new(cart,r.p,function() end)
  gear.audio,gear.game=r.game.audio,r.game
  Strip.to(gear,"radio")
  gear.radio.x,gear.radio.y=x,y
  gear.radio:pointer(x,y)
  gear.radio.drag=nil
  for _=1,30 do gear:update(1/60) end
  gear:keypressed("x") gear:keypressed("x")
  r.asked={}
end
local function on(r) return r.game.audio.radio end

-- 1. The flute from the dial to Snorlax, past somebody who only talks.
do
  local r=field(19,1354,306,"up")
  local fought
  function r.game.startBattle(game,species,_,after)
    fought=species
    game.audio:play(1108)
    game.audio:play(game.player.map)
    after("won")
  end
  r:walk(19,1354,305,"up")
  check(not fought and r.messages["346/2"],"Snorlax sleeps")
  listen(r,112,76)
  check(on(r)==MARCH or on(r)==1099 or on(r)==1169 or on(r)==1170 or on(r)>=1217,"a tune plays on")
  r:talk("up")
  check(not fought and on(r),"it wakes to no other tune, and the talk doesn't end that")
  listen(r,128,48)
  eq(on(r),FLUTE,"the flute plays on")
  r:press("down") r:press("up")
  eq(on(r),FLUTE,"a few steps don't end it")
  r:talk("up")
  check(fought==143,"Snorlax wakes")
  eq(on(r),nil,"the battle ends the radio")
end

-- 2. What ends it and what doesn't.
do
  local r=field(19,1376,304,"right")
  local audio=r.game.audio
  listen(r,128,48)
  Travel.set(r.game,"bike")
  check(on(r)==FLUTE and not r.p.song and #r.asked==0,"no Bicycle tune over the radio")
  Travel.set(r.game,nil)
  check(on(r)==FLUTE and #r.asked==0 and not audio.override,"nor anything after it")
  Travel.set(r.game,"bike") Travel.set(r.game,nil)
  audio:fanfare(1183)
  eq(on(r),FLUTE,"a jingle comes in between")
  audio:play(r.p.map)
  eq(on(r),nil,"other music ends it")
  Travel.set(r.game,"bike")
  check(r.p.song==Travel.song and r.asked[#r.asked]==Travel.song,"then the Bicycle has its tune again")
  Travel.set(r.game,nil)
  listen(r,128,48)
  audio:stopMusic()
  eq(on(r),nil,"silence ends it")
  -- Through the gate, and over the edge of a map.
  r=field(19,1400,305,"right")
  listen(r,128,48)
  r:press("right") r:press("right")
  check(r.p.map==425 and not on(r),"a door ends it")
  r=field(78,391,191,"down")
  listen(r,112,76)
  check(on(r),"a tune in Goldenrod City")
  r:press("down")
  check(r.p.map==41 and not on(r),"the edge of a map ends it")
end

-- 3. On the water.
do
  local r=field(427,10,19,"up")
  local p,audio=r.p,r.game.audio
  local function boat(quiet,radio)
    p.travel,p.flags["2458"],audio.radio=nil,quiet or nil,radio
    r.asked={}
    p.travel="surf"
    Travel.music(r.game,true)
    local afloat=audio.override
    local during=on(r)
    Travel.ashore(r.game)
    return afloat,during,on(r)
  end
  local a,b,c=boat()
  check(a==1014 and not b and not c and r.asked[1]==1014 and r.asked[2]==427,"the tune of Surf, and back")
  a,b,c=boat(nil,FLUTE)
  check(b==FLUTE and c==nil,"the radio goes on afloat and ends ashore")
  a,b,c=boat(true)
  check(a==nil and r.asked[1]==427,"Cerulean Gym keeps its own music")
  a,b,c=boat(true,FLUTE)
  check(b==FLUTE and c==FLUTE,"and there the radio goes on ashore as well")
  p.flags["2458"]=nil
  Index.ops[814].run({p=p})
  check(p.flags["2458"],"814 sets that flag")
  Travel.enter(p)
  check(not p.flags["2458"],"the next map clears it")
end

T.finish()
