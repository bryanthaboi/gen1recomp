-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/flash_test.lua
-- Flash, the Dark Cave both ways, Mt. Mortar with the Karate King, Routes 45
-- and 46, and what the radio and a Flute do to wild Pokémon. The maps are
-- opened for this test even while the region file keeps them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Flash and dark caves")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="johtoextra" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Glow=require("src.core.game4.field.Glow")
local MenuMoves=require("src.core.game4.field.MenuMoves")
local Profile=require("src.core.game4.Profile")
local Script=require("src.core.game4.field.Script")
local Weather=require("src.core.game4.field.Weather")
local Wild=require("src.core.game4.battle.Wild")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq=T.check,T.eq

local R45,R46,MORTAR,EAST,WEST,FALLS,UP,KIYO=47,48,119,123,176,250,251,252
local FLASH,SURF,STRENGTH,SMASH=148,57,70,249
local LIT=2419
local tick=1/30

-- slot 1 knows what a player needs here, unless moves says otherwise.
local function start(map,x,z,dir,change,moves)
  local p=goldenrod(0,155)
  for _,badge in ipairs({2,3,4,5,6}) do Profile.giveBadge(p,badge) end
  p.map,p.x,p.z,p.dir=map,x,z,dir or "up"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    s.order[#s.order+1]=b.."/"..i
    if os.getenv("TRACE") then print("",b.."/"..i,(text:gsub("%s+"," "))) end
  end})
  r.order={}
  local mon=r.p.party[1]
  for i,move in ipairs(moves or {FLASH,SURF,STRENGTH,SMASH}) do
    mon.moves[i],mon.pp[tostring(move)]=move,15
  end
  return r
end
local function heard(r)
  local list=table.concat(r.order," ")
  r.order={}
  return list
end
local function continue(r)
  r.game.adopted=nil
  return r:continue()
end
-- The way over land and water, through caves, as key presses. A step onto the
-- water asks for Surf first. Without a goal it returns every place there is.
local ways={"up","down","left","right"}
local function way(r,map,x,z)
  local w,p=r.w,r.p
  local open,seen,at={{map=p.map,x=p.x,z=p.z,y=p.y,surf=p.travel=="surf"}},{},1
  while open[at] do
    local c=open[at]
    at=at+1
    if c.map==map and c.x==x and c.z==z then
      local list={}
      while c.from do table.insert(list,1,c);c=c.from end
      return list
    end
    for _,dir in ipairs(ways) do
      local to=w:step(c.map,c.x,c.z,dir,true,nil,{y=c.y,travel=c.surf and "surf" or nil})
      local mount=not c.surf and w:canSurf(c.map,c.x,c.z,dir,c.y)
      for _,d in ipairs({to or false,mount or false}) do
        if d and Maps.region[d.map]=="johtoextra" then
          local surf=d==mount or c.surf and not d.land and not d.warp
          local key=d.map..":"..d.x..","..d.z
          if not seen[key..tostring(surf)] then
            seen[key..tostring(surf)],seen[key]=true,true
            open[#open+1]={map=d.map,x=d.x,z=d.z,y=d.y or w:height(d.map,d.x,d.z),surf=surf,from=c,dir=dir,mount=d==mount}
          end
        end
      end
    end
  end
  return not map and seen
end
-- Goes there. A trainer on the way only means another look at the map.
local function cross(r,map,x,z,face)
  for _=1,24 do
    if r:at(map,x,z) then
      if face then r:talk(face) end
      return true
    end
    local list=way(r,map,x,z)
    if not list then return false end
    for _,s in ipairs(list) do
      if s.mount then r:talk(s.dir) else r:press(s.dir) end
      if not r:at(s.map,s.x,s.z) then break end
    end
  end
  return false
end
local function rock(r,id)
  local o=r.w:object(r.p.map,id)
  return o.x..","..o.z..(r:shown(id) and "" or " gone")
end
local function person(r,script)
  for _,o in ipairs(r.w:allObjects(r.p.map)) do if o.script==script then return o end end
end

-- 1. The menu: only in a cave that is dark, and once.
local r=start(WEST,6,26,"right")
local flash
for _,field in ipairs(MenuMoves.of(r.p.party[1])) do if field.move==FLASH then flash=field end end
T.same(Script.missing(cart,WEST,10013),{},"nothing is missing from the script")
eq(MenuMoves.refusal(r.game,flash),nil,"Flash works in the Dark Cave")
r.p.badgeSet={}
eq(MenuMoves.refusal(r.game,flash),nil,"without any badge")
r.p.flags[tostring(LIT)]=true
eq(MenuMoves.refusal(r.game,flash),101,"but not in light")
for _,map in ipairs({R45,R46,MORTAR,KIYO}) do
  local other=start(map,({[R45]=650,[R46]=628,[MORTAR]=45,[KIYO]=32})[map],({[R45]=199,[R46]=330,[MORTAR]=49,[KIYO]=69})[map])
  eq(MenuMoves.refusal(other.game,flash),101,"nor on map "..map)
end

-- 2. The script. The partner does it if it is the one, and else the banner.
local CutIn=require("src.core.game4.field.CutIn")
local banner,play=CutIn.banner,Glow.play
local banners,glows=0,{}
function CutIn.banner(...) banners=banners+1;return banner(...) end
function Glow.play(show,step,period) glows[#glows+1]=step.."/"..period;return play(show,step,period) end
local function use(r,slot,follower)
  banners,glows,r.order=0,{},{}
  r.game.follower=follower and {x=5,z=26,dir="right"} or nil
  MenuMoves.use(r.game,flash,slot)
  r:drain()
  return heard(r)
end
r=start(WEST,6,26,"right")
eq(use(r,1,true),"211/28","Flash says who uses it")
check(r:flag(LIT) and banners==0,"the partner lights the cave")
eq(table.concat(glows," "),"16/2 16/2","and turns white twice")
r=start(WEST,6,26,"right")
use(r,1)
check(r:flag(LIT) and banners==1 and not glows[1],"a partner that isn't there is on the banner")
r=start(WEST,6,26,"right",function(p)
  local second={}
  for k,v in pairs(p.party[1]) do second[k]=v end
  second.moves,second.pp={FLASH},{[tostring(FLASH)]=20}
  p.party[2]=second
end)
use(r,2,true)
check(r:flag(LIT) and banners==1 and not glows[1],"as is one further back in the party")
r=start(WEST,6,26,"right")
r.p.travel="surf"
use(r,1,true)
check(r:flag(LIT) and banners==1 and not glows[1],"and one that carries the player")
CutIn.banner,Glow.play=banner,play

-- How long it all takes, one field update at a time.
r=start(WEST,6,26,"right")
r.game.follower,r.game.time=nil,100
r.ev:begin(10013)
local at,last
for n=1,2000 do
  if r.game.dialog then r.game.textTime=1e7;r.game:advance("z") end
  r.game.time=r.game.time+tick
  if r.ev.thread then r.ev:update(tick) end
  if r.w.flashing and not at then at=n end
  if at and r.ev.thread and Weather.flash(r.w,r.game.time) then last=n end
  if at and not r.ev.thread then
    check(last<n,"the light has stopped growing before the player may go")
    check(n-at>=42 and n-at<=46,"after 42 updates, not "..n-at)
    break
  end
end
local function lit(n) return Weather.flash({flashing=0},n*tick) end
local whites,sizes={},{}
for n=0,40 do whites[n],sizes[n]=lit(n) end
check(whites[0]==0 and whites[3]==0.5 and whites[6]==1 and whites[7]==1,"white in six updates")
check(math.abs(whites[8]-5/6)<1e-9 and whites[13]==0 and whites[39]==0,"and back in six")
check(sizes[15]==1 and sizes[16]==1.125 and sizes[27]==2.5 and sizes[39]==4,"then the light grows for 24")
eq(whites[40],nil,"and that is all")
eq(Weather.light({},{flags={}},0),1,"a small light")
eq(Weather.light({},{flags={[tostring(LIT)]=true}},0),4,"four times as wide with Flash")
eq(Weather.light({flashing=0},{flags={[tostring(LIT)]=true}},0),1,"which starts small")

-- The partner's own light, the Flash of 16/2 and the Teleport of 2/1.
local function shine(step,period,to)
  local list={}
  for n=1,to do list[n]=Glow.at(n,step,period)*16 end
  return table.concat(list," ")
end
eq(shine(16,2,6),"0 16 16 16 0 0","white for three updates")
eq(Glow.length(16,2),6,"of six")
eq(shine(2,1,8),"0 2 2 4 4 6 6 8","or slowly")
check(Glow.at(16,2,1)==1 and Glow.at(32,2,1)==0 and Glow.length(2,1)==33,"there and back")

-- 3. The flag lasts from cave to cave and through a save, but not outside.
r=start(WEST,26,5,"up")
r.p.flags[tostring(LIT)]=true
check(continue(r) and r:flag(LIT),"Continue is still in the light")
r:press("up")
check(r:at(EAST,6,57) and r:flag(LIT),"and so is the next cave")
r=start(EAST,59,4,"right")
r.p.flags[tostring(LIT)]=true
r:press("right")
r:press("down")
check(r.p.map==R45,"out on Route 45")
check(not r:flag(LIT),"it is over")

-- 4. The Dark Cave from Route 31: Surf, a boulder and three rocks.
r=start(WEST,6,26,"right")
local reach=way(r)
check(reach["176:26,5"] and reach["176:27,20"],"Surf leads to the boulder and the other half")
check(not reach["176:55,55"],"which closes the way to Route 46")
check(cross(r,WEST,27,20),"at the boulder")
r:press("right")
eq(rock(r,0),"28,20","it doesn't move by itself")
r:talk("right")
for _=1,3 do r:press("right") end
eq(rock(r,0),"30,20","Strength moves it out of the way")
check(cross(r,WEST,40,14,"up"),"up to the rock in the north")
eq(rock(r,2),"40,13 gone","which breaks")
check(cross(r,WEST,55,52,"down"),"down to the last rock")
eq(rock(r,3),"55,53 gone","which breaks as well")
check(cross(r,WEST,55,55),"and out to Route 46")
r:press("down")
if r.p.map==WEST then r:press("down") end
check(r.p.map==R46,"by the south")
-- And back in from there.
r=start(WEST,55,55,"up")
check(not way(r,WEST,29,20),"the rock stands again")
check(cross(r,WEST,55,54,"up") and way(r,WEST,29,20),"and breaks from this side")
check(cross(r,WEST,29,20,"left"),"at the boulder again")
for _=1,5 do r:press("left") end
check(way(r,WEST,6,26)~=false,"the way to Route 31 is open")
check(cross(r,WEST,6,26),"and there it is")

-- The other half: from Route 45 to Route 31, but over ledges on the way.
r=start(EAST,59,4,"left")
check(way(r,EAST,6,56) and cross(r,EAST,6,56),"from Route 45 through to the west")
r=start(EAST,6,56,"up")
eq(way(r,EAST,59,4),false,"the ledges only go one way")
-- The man with the BlackGlasses (item 240).
r=start(EAST,59,4,"left")
local man=person(r,1)
check(cross(r,EAST,man.x,man.z+1,"up"),"a man in the dark")
eq(r:count(240),1,"gives his BlackGlasses")
check(heard(r):find("127/0 .*127/2$"),"and says so")
r:talk("up")
check(r:count(240)==1 and heard(r)=="127/2","but once")
r=start(EAST,man.x,man.z+1,"up",function(p) p.inventory["240"]=999 end)
r:talk("up")
check(heard(r)=="127/0 127/3" and r:count(240)==999,"with a full Bag he keeps them")

-- 5. Routes 45 and 46.
r=start(R45,650,199,"down")
reach=way(r)
check(reach["48:628,330"] and reach["48:618,367"],"Route 45 leads down into Route 46")
check(cross(r,R46,618,367),"past everybody")
eq(r.blackouts,0,"in good health")
local fought=0
for _ in pairs(r.battles) do fought=fought+1 end
check(fought>0,"with trainers on the way")
eq(way(r,R45,650,199),false,"and the ledges only go one way")
r=start(R46,626,381,"up")
eq(way(r,R46,628,330),false,"from the south nobody gets to the cave")

-- 6. Mt. Mortar. The falls are a wall until Waterfall is there, for walkers
-- and on the water. Behind them are the second floor and the Karate King.
r=start(MORTAR,20,45,"up")
local falls=0
for z=0,60 do for x=0,95 do
  if (r.w:tile(MORTAR,x,z) or 0)%256==19 then
    falls=falls+1
    check(not r.w:canSurf(MORTAR,x,z+1,"up") and not r.w:step(MORTAR,x,z+1,"up",true,nil,{travel="surf",y=r.w:height(MORTAR,x,z+1)}),
      "the falls at "..x..","..z)
    check(not r.w:step(MORTAR,x,z-1,"down",true,nil,{travel="surf",y=r.w:height(MORTAR,x,z-1)}),"and from above")
  end
end end
eq(falls,15,"one waterfall")
reach=way(r)
check(reach["250:50,72"] and not reach["250:67,53"],"a boulder shuts the west off")
check(cross(r,FALLS,50,72,"right"),"up to it")
for _=1,3 do r:press("right") end
eq(rock(r,0),"53,72","and past it")
reach=way(r)
check(reach["250:67,53"] and not reach["251:27,54"] and not reach["252:41,19"],"to more of the first floor")
r=start(MORTAR,45,49,"up")
reach=way(r)
check(reach["119:45,23"] and reach["252:26,39"] and not reach["119:45,21"] and not reach["252:41,19"],
  "the middle leads to the foot of the falls and into the basement")
r=start(MORTAR,45,21,"up",function(p) p.travel="surf" end)
reach=way(r)
check(reach["251:27,54"] and reach["252:41,19"],"from the top it goes on to the Karate King")
check(cross(r,KIYO,41,19),"who is down below")
check(cross(r,KIYO,26,37,"down"),"by the boulder of the basement")
for _=1,4 do r:press("down") end
check(way(r,KIYO,32,69),"which opens a short way out")

-- Kiyo: a battle, then a Tyrogue for anybody with room.
local TYROGUE,BEATEN=236,158
local function king(change)
  local run=start(KIYO,41,19,"up",change)
  return run,person(run,1)
end
r=king()
local party=#r.p.party
r:talk("up")
eq(heard(r),"121/0 121/1 121/2 121/5 121/3","Kiyo loses and keeps his word")
check(r.battles[BEATEN]==1,"after a battle")
local tyrogue=r.p.party[party+1]
check(tyrogue and tyrogue.species==TYROGUE and tyrogue.level==10 and tyrogue.nickname=="Silver","a Tyrogue with a name")
r:talk("up")
check(heard(r)=="121/3" and #r.p.party==party+1 and r.battles[BEATEN]==1,"there is only one")
check(continue(r),"and Continue knows it")
r=king(function(p)
  for i=2,6 do
    local copy={}
    for k,v in pairs(p.party[1]) do copy[k]=v end
    p.party[i]=copy
  end
end)
r:talk("up")
eq(heard(r),"121/0 121/1 121/4","no room for it")
r.p.party[6]=nil
r:talk("up")
eq(heard(r),"121/1 121/2 121/5 121/3","he waits without another battle")
check(#r.p.party==6 and r.battles[BEATEN]==1,"until there is")
r=king()
r.lose[BEATEN]=true
r:talk("up")
check(r.blackouts==1 and #r.p.party==party and r.p.map~=KIYO,"who loses goes back")

-- 7. The radio, Flutes and the snow. chance() is how many of the first rolls
-- from 1 to 100 go on to the second, share() how many of those bring something.
local grass=Wild.table(cart,Maps[R45].land)
local function rolls(...)
  local list,i={...},0
  return function() i=i+1;return list[i] or 1 end
end
local function chance(context,hour)
  local n=0
  for i=1,100 do if Wild.roll(cart,grass,rolls(i),hour or 12,context) then n=n+1 end end
  return n
end
local function share(context)
  local n=0
  for i=1,100 do if Wild.roll(cart,grass,rolls(1,i),12,context) then n=n+1 end end
  return n
end
eq(chance({}),20,"walking")
eq(chance({radio="march"}),45,"with the march")
eq(chance({running=true,radio="march"}),65,"running")
eq(chance({running=true,radio="lullaby"}),15,"with the lullaby")
eq(chance({bike=true,radio="lullaby"}),45,"on the Bicycle")
eq(chance({veryTall=true,turns=4,radio="march"}),100,"never more than sure")
eq(chance({radio="lullaby"}),100,"20 less 25 is 251 for a byte: walking with the lullaby is sure")
eq(chance({turns=1,radio="lullaby"}),100,"still after one turn")
eq(chance({turns=2,radio="lullaby"}),25,"but not after two")
eq(chance({radio="hoenn"}),20,"the Sounds change no rate")
local base=grass.u8(0)
eq(share({}),base,"the rate of the route")
eq(share({flute=1}),math.floor(base/2),"the Black Flute halves it")
eq(share({flute=2}),base+math.floor(base/2),"the White Flute adds half")
eq(share({flute=2,lead={ability=0,level=5,item=224}}),math.floor((base+math.floor(base/2))*2/3),"before the Cleanse Tag")
eq(share({weather=5,lead={ability=81,level=5}}),math.floor(base/2),"Snow Cloak halves it in snow")
eq(share({weather=0,lead={ability=81,level=5}}),base,"and only there")
-- The slots of each Sound in every period, on every table that has them.
local seen={hoenn=0,sinnoh=0}
for id=0,141 do
  local ok,wild=pcall(Wild.table,cart,id)
  if ok and wild.u8(0)>0 then
    for radio,offset in pairs({hoenn=92,sinnoh=96}) do
      for _,hour in ipairs({6,12,22}) do
        for _,q in ipairs({{45,0},{55,0},{65,2},{75,2}}) do
          local species,level=Wild.roll(cart,wild,rolls(1,1,q[1]),hour,{radio=radio})
          local _,own=Wild.roll(cart,wild,rolls(1,1,q[1]),hour)
          if species~=wild.u16(offset+q[2]) or level~=own then check(false,radio.." in table "..id) end
          if species>0 then seen[radio]=seen[radio]+1 end
        end
        for _,roll in ipairs({1,40,81,100}) do
          if Wild.roll(cart,wild,rolls(1,1,roll),hour,{radio=radio})~=Wild.roll(cart,wild,rolls(1,1,roll),hour) then
            check(false,radio.." leaves slot of "..roll.." in table "..id)
          end
        end
      end
    end
  end
end
check(seen.hoenn>0 and seen.sinnoh>0,"both Sounds bring somebody")
-- A Flute is heard until the next map.
r=start(R45,650,199,"down")
r.p.flute=2
check(continue(r) and r.p.flute==2,"Continue still hears it")
r.p.x,r.p.z,r.p.dir=650,199,"up"
r:press("up")
check(r.p.map==EAST and r.p.flute==nil,"but no cave does")
local Audio=require("src.core.game4.Audio")
local silent=Audio.new(cart)
silent:play(1100,true)
eq(Wild.radio({audio=silent}),"march","the march counts without sound")
silent:stopMusic()
eq(Wild.radio({audio=silent}),nil,"until it ends")
-- What plays is what counts, from the step on.
r=start(R45,650,199,"down")
for song,name in pairs({[1099]="lullaby",[1100]="march",[1169]="hoenn",[1170]="sinnoh",[1101]=false,[1000]=false}) do
  r.game.audio.id=song
  eq(Wild.radio(r.game),name or nil,"song "..song)
end
r.game.audio.id,r.p.flute=1100,1
r.game.wild={steps=9,turns=0}
r.w.tile=function() return 2 end
local context=Wild.step(r.game)
check(context and context.radio=="march" and context.flute==1 and context.weather==0,"a step knows the radio, the Flute and the weather")
-- Another map without a warp: three quiet steps.
r.p.map=R46
r.game.wild.turns=3
for i=1,3 do eq(Wild.step(r.game),nil,"quiet step "..i.." after the edge") end
context=Wild.step(r.game)
check(context and context.turns==0,"and the turns are forgotten")
T.finish()
