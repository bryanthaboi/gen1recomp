-- The three rods: what bites and how often, where they work, and the race to
-- press A, in the field updates of fishing.c.
local T=require("tests.harness").suite("HeartGold fishing")
local Wild=require("src.core.game4.battle.Wild")
local Fishing=require("src.core.game4.field.Fishing")
local Reader=require("src.import.gen5.Binary").reader
local function noop() end

-- ------- odds, on a table where rod r has species r*10+slot, levels 5 to 9

local bytes={}
for i=1,0xC4 do bytes[i]=0 end
bytes[4],bytes[5],bytes[6]=25,50,75
for rod,at in ipairs({0x80,0x94,0xA8}) do
  for slot=0,4 do
    local o=at+slot*4
    bytes[o+1],bytes[o+2],bytes[o+3]=9,5,rod*10+slot
  end
end
bytes[0xC1],bytes[0xC3]=99,98 -- the night's fish, and the one of a swarm
local sheet=Reader(string.char(unpack(bytes)))
-- Species 12 and 14 are Steel, 23 is Electric.
local cart={member=function(_,_,species)
  local kind=(species==12 or species==14) and 8 or species==23 and 13 or 11
  return string.rep("\0",6)..string.char(kind,kind)..string.rep("\0",30)
end}
local function rolls(...)
  local list,i={...},0
  return function(n) i=i+1;return assert(list[i],"unexpected roll of "..n) end
end
local function fish(rod,random,context,hour) return Wild.fish(cart,sheet,random,hour or 12,rod,context) end

for rod,rate in ipairs({25,50,75}) do
  T.eq(fish(rod,rolls(rate,1,1)),rod*10,"rod "..rod.." bites up to "..rate)
  T.eq(fish(rod,rolls(rate+1)),nil,"and not above it")
  T.eq(fish(rod,rolls(math.min(100,rate+20),1,1),{lead={ability=0},bonus=20}),rod*10,"friendship adds to it")
end
T.eq(fish(1,rolls(46),{lead={ability=0},bonus=20}),nil,"but no more than its share")
for _,ability in ipairs({60,21}) do
  T.eq(fish(1,rolls(50,1,1),{lead={ability=ability,level=5}}),10,"Sticky Hold and Suction Cups double the rate")
  T.eq(fish(1,rolls(51),{lead={ability=ability,level=5}}),nil,"exactly")
  T.eq(fish(1,rolls(90,1,1),{lead={ability=ability,level=5},bonus=20}),10,"friendship is doubled with it")
end
for _,ability in ipairs({71,99,35,1,73,95}) do
  T.eq(fish(1,rolls(25,1,1),{lead={ability=ability,level=5,item=224}}),10,"what changes the rate on land doesn't here")
end
for i,roll in ipairs({1,40,41,70,71,85,86,95,96,100}) do
  T.eq(fish(1,rolls(1,roll,1)),10+math.floor((i-1)/2),"slot at "..roll)
end
T.same({fish(1,rolls(1,1,1))},{10,5},"lowest level")
T.same({fish(1,rolls(1,1,5))},{10,9},"highest level")
T.same({fish(1,rolls(1,1,1,2),{lead={ability=46,level=5}})},{10,9},"Pressure raises half of them")
T.same({fish(1,rolls(1,1,1,1),{lead={ability=46,level=5}})},{10,5},"and leaves the others")
T.eq(fish(1,rolls(1,1,1,1),{lead={ability=51,level=10}}),nil,"Keen Eye keeps weak ones away")
T.eq(fish(1,rolls(1,1,1,2),{lead={ability=51,level=10}}),10,"half of the time")
T.eq(fish(1,rolls(1,1,2),{lead={ability=51,level=10}}),10,"and never stronger ones")
T.eq(fish(1,rolls(1,1,2,1),{lead={ability=42,level=5}}),14,"Magnet Pull finds the Steel types")
T.eq(fish(2,rolls(1,1,1,1),{lead={ability=9,level=5}}),23,"Static the Electric one")
T.eq(fish(1,rolls(1,1,1),{lead={ability=0,level=50},repel=50}),10,"Repel does nothing")

-- The night's fish takes one slot of the better rods.
for hour,night in pairs({[3]=true,[4]=false,[19]=false,[20]=true}) do
  T.eq(fish(1,rolls(1,90,1),nil,hour),13,"Old Rod at "..hour)
  T.eq(fish(2,rolls(1,90,1),nil,hour),night and 99 or 23,"Good Rod at "..hour)
  T.eq(fish(3,rolls(1,50,1),nil,hour),night and 99 or 31,"Super Rod at "..hour)
  T.eq(fish(3,rolls(1,90,1),nil,hour),33,"its other slots stay at "..hour)
end

-- Many casts with a steady generator, as shares of 100000.
do
  local seed=12345
  local function random(n) seed=(seed*16807)%2147483647;return seed%n+1 end
  for rod,rate in ipairs({25,50,75}) do
    local count,levels,none={},{},0
    for _=1,100000 do
      local species,level=fish(rod,random)
      if species then count[species]=(count[species] or 0)+1;levels[level]=(levels[level] or 0)+1
      else none=none+1 end
    end
    T.check(math.abs((100000-none)/1000-rate)<0.8,"rod "..rod.." gets a bite in "..rate.."% of the casts")
    for slot,share in pairs({[0]=40,[1]=30,[2]=15,[3]=10,[4]=5}) do
      T.check(math.abs(count[rod*10+slot]/(100000-none)*100-share)<1,"slot "..slot.." comes "..share.."% of the time")
    end
    for level=5,9 do T.check(math.abs(levels[level]/(100000-none)-0.2)<0.012,"level "..level.." as often as the others") end
  end
end

-- ------- the picture

local function frames(anim,n)
  local list={}
  for i=0,n do list[#list+1]=Fishing.frame(anim,i) end
  return table.concat(list," ")
end
T.eq(frames("cast",17),"0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 15 15","the rod goes out")
T.eq(frames("reel",16),"14 13 12 11 10 9 8 7 6 5 4 3 2 1 0 0 0","and comes in")
T.eq(frames("bite",11),"14 13 12 11 10 11 12 13 14 15 15 15","it bobs")
T.eq(frames("bite",80),frames("bite",39).." "..frames("bite",40),"every 40 updates")

-- ------- where it works

local function ground(here,front,low,high)
  return {tile=function(_,_,x,z) return (x==5 and z==5) and here or front end,
    height=function(_,_,_,_,y) return (y or 0)*2<low+high and low or high end}
end
local function ask(world,y,travel,flags)
  return select(2,Fishing.refusal({world=world,player={map=60,x=5,z=5,y=y,dir="down",travel=travel,flags=flags or {}}}))
end
for _,kind in ipairs({16,17,18,19,20,21,25,42,80,81,82,83,115,120,124}) do
  T.eq(ask(ground(0,kind,0,0)),nil,"water "..kind)
  T.eq(ask(ground(kind,kind,0,0),0,"surf"),nil,"and from the water")
end
for _,kind in ipairs({0,2,8,22,23,24,33,112,113,114}) do T.eq(ask(ground(0,kind,0,0)),37,"not at "..kind) end
T.eq(ask(ground(112,21,0,0)),37,"nor from the end of a bridge")
T.eq(ask(ground(113,21,0,64),64),37,"nor from the bridge")
T.eq(ask(ground(115,21,0,0),0),37,"even with nothing below")
T.eq(ask(ground(113,21,0,64),0),nil,"but from under it")
T.eq(ask(ground(115,115,0,64),0,"surf"),nil,"also on the water")
T.eq(ask(ground(0,21,0,0),0,nil,{["2401"]=true}),118,"not with a companion")
T.eq(ask(ground(0,21,0,0),0,nil,{["2409"]=true}),119,"nor in the Rocket costume")

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end

-- ------- on the real maps, with held buttons

local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Game=require("src.core.Game4")
local Bag=require("src.core.game4.Bag")
local Maps=require("src.core.game4.Maps")
local Menu=require("src.core.game4.FieldMenu")
local Profile=require("src.core.game4.Profile")
local World=require("src.core.game4.World")
local Battle=require("src.core.game4.battle.Battle")
local Transition=require("src.core.game4.battle.Transition")

local clock,hour=os.date,12
os.date=function(format,time)
  local now=clock(format,time)
  if format=="*t" and not time then now.hour=hour end
  return now
end

-- dice answers random(n), by n; anything left out is the highest roll.
local function open(map,x,z,dir,dice)
  local p=Profile.new(0,"Ethan")
  p.party={{species=155,level=5,moves={33},isStarter=true,friendship=70},{species=158,level=5,moves={10}}}
  p.box,p.starter={},155
  p.map,p.x,p.z,p.dir=map,x,z,dir
  p.inventory={["445"]=1,["446"]=1,["447"]=1}
  local game=Game.new()
  game.input:init(true)
  game.log,game.now={},0
  game.audio={update=noop,ambient=noop,stopEffect=noop,cry=noop,play=noop,
    effect=function(_,id) game.log[#game.log+1]=id.."@"..game.now end}
  game.scene={lifting=noop,update=noop,height=function() return 0 end,world={player=p}}
  game.dice=dice or {}
  game.cart,game.strict=cart,true
  game.world=World.new(cart,function(n)
    local roll=game.dice[n]
    if type(roll)=="table" then roll=table.remove(roll,1) end
    return roll or n
  end)
  game.world:setPlayer(p)
  game.dialogue=require("src.core.game4.Dialogue").new(cart)
  game.font=require("src.core.game4.Font").new(cart)
  game.hud=require("src.core.game4.Hud").new(cart,game.font)
  function game.startBattle(self,species,level) self.fought={species,level,hooked=self.hooked} end
  game.player=p
  Profile.prepare(p)
  game:place()
  for _=1,30 do game:update(1/60) end
  assert(not game.events.thread and not game.dialog,"the map opened with a scene")
  return game
end
-- Uses a rod from the Bag. Returns the Bag, or nil once it has closed.
local function use(game,id)
  local panel=require("tests.gen4.support.bag"){player=game.player,game=game,items={id},selection=1,pocket=8,cart=cart,
    messages=game.dialogue,audio=game.audio}
  local menu=setmetatable({panel=panel},Menu)
  panel.onClose=function() menu.panel=nil end
  game.menu,game.now=menu,0
  Bag.keypressed(panel,"z");Bag.keypressed(panel,"z") -- the rod, USE
  game.log={}
  return game.menu and panel or nil
end
-- One field update is two steps. A is pressed in the ones named.
local function run(game,presses,limit)
  local at={}
  for _,n in ipairs(presses or {}) do at[n]=true end
  for n=1,limit or 400 do
    game.now=n
    if at[n] then game.input:keypressed("z") end
    game:update(1/60);game:update(1/60)
    if at[n] then game.input:keyreleased("z") end
    if game.dialog or not game.events.thread then return n end
  end
  return "nothing"
end
local function dismiss(game)
  game.textTime=1e7
  game:advance("z")
  for n=1,20 do
    game.now=n
    game:update(1/60);game:update(1/60)
    if not game.events.thread then return n end
  end
end
-- The line of bank 40 on the screen.
local function said(game)
  for line=49,52 do if game.dialog==game.dialogue:message(40,line) then return line end end
end

local east={60,700,398,"right"}
local function at(place,dice) return open(place[1],place[2],place[3],place[4],dice) end
-- Away from the water and up on a bridge the Bag stays open.
local game=at({60,695,398,"right"})
for _,id in ipairs({445,446,447}) do
  local panel=use(game,id)
  T.check(panel and game.dialogue:message(40,37,"Ethan"):find(panel.notice,1,true)==1,"rod "..id.." is refused away from the water")
end
T.check(not game.events.thread and not game.fishing,"and nothing happens")
game=at({77,277,274,"left"})
T.check(use(game,445),"nor does it work from the bridge in Olivine City")

-- Nothing bites: 34 updates for the cast and 120 of waiting, with one shared.
game=at(east)
T.check(not use(game,445) and game.fishing,"the Bag closes and the rod goes out")
local n=run(game)
T.same({n,said(game)},{153,49},"not even a nibble")
T.eq(game.log[1],"1615@10","the rod is heard going out")
T.check(game.events.thread and dismiss(game)==4 and not game.fishing,"three updates later it is put away")
T.eq(game.fought,nil,"no battle")

-- A press too soon loses it, bite or not. During the cast A does nothing.
for _,dice in ipairs({{},{[100]=1}}) do
  game=at(east,dice)
  use(game,445)
  T.same({run(game,{1,10,20,30,50}),said(game)},{50,51},"reeled in too quickly")
  dismiss(game)
  T.eq(game.fought,nil,"and lost")
end

-- A bite after one to four seconds, and the time for each rod.
for i,id in ipairs({445,446,447}) do
  for wait=1,4 do
    game=at(east,{[100]={1,1,100},[4]=wait})
    game.follower=nil
    game.player.party[1].mood,game.followingMon=-10,game.player.party[1]
    use(game,id)
    local bite=33+wait*30
    local last=bite+({45,30,15})[i]
    T.same({run(game),said(game)},{last,50},"rod "..id.." after "..wait.." s: it got away")
    T.eq(game.log[2],"1501@"..bite,"the mark appears when it bites")
    T.eq(game.player.emote,9,"over the player")
    dismiss(game)
    T.check(not game.fought and not game.player.emote,"and leaves")
  end
end
local function hook(id,setup,press,place,dice)
  local g=at(place or east,dice or {[100]={1,1,100},[4]=1})
  g.followingMon=g.player.party[1]
  g.player.party[1].mood=-10
  if setup then setup(g,g.player.party[1]) end
  use(g,id)
  return g,run(g,{press})
end

-- What the partner's mood adds to that time.
for _,case in ipairs({{-10,0,0,0},{-9,9,6,3},{9,9,6,3},{10,15,12,6},{49,15,12,6},{50,21,18,9},{99,21,18,9},
    {100,30,24,12},{127,30,24,12}}) do
  for i,id in ipairs({445,446,447}) do
    local time=({45,30,15})[i]+case[i+1]
    local _,got=hook(id,function(_,mon) mon.mood=case[1] end)
    T.eq(got,63+time,"mood "..case[1].." gives rod "..id.." "..time.." updates")
  end
end

-- Landed: the last moment counts, the fish is reeled in for 16 updates.
game,n=hook(445,nil,63+1)
T.eq(said(game),52,"landed at once")
game,n=hook(445,nil,107)
T.same({n,said(game),game.player.emote},{107+16,52},"landed at the last moment")
T.eq(game.fought,nil,"the battle waits for the message")
dismiss(game)
T.same(game.fought,{129,10,hooked=true},"a level 10 Magikarp is fought, and it was fished")
T.eq(require("src.core.game4.Records").get(game.player,11),1,"a landed one is counted")

-- Friendship is worth up to 50% more bites, on the Bicycle and the water too.
for _,case in ipairs({{99,25},{100,45},{149,45},{150,55},{199,55},{200,65},{249,65},{250,75},{255,75}}) do
  for roll=case[2],case[2]+1 do
    game=at(east,{[100]=roll})
    game.player.party[1].friendship=case[1]
    T.eq(Fishing.roll(game,1,game.world.random)~=nil,roll==case[2],"friendship "..case[1].." and roll "..roll)
  end
end
game=at(east,{[100]=75})
game.player.party[1].friendship,game.player.travel=255,"bike"
T.check(Fishing.roll(game,1,game.world.random),"the partner in its Ball still helps")
game.player.party[1].hp=0
T.eq(Fishing.roll(game,1,game.world.random),nil,"but not a fainted one")

-- It may notice the bite itself.
for _,case in ipairs({{99,1,false},{100,20,true},{100,21,false},{150,30,true},{200,40,true},{255,50,true},{255,51,false}}) do
  local function walks(g,mon)
    mon.friendship=case[1]
    g.follower={x=699,z=398,dir="right"}
  end
  -- The rate, the slot, then who notices.
  game=at(east,{[100]={1,1,case[2]},[4]=1})
  walks(game,game.player.party[1])
  use(game,445)
  run(game,nil,64)
  T.same({game.follower.emote,game.player.emote},case[3] and {9} or {nil,9},"friendship "..case[1]..", roll "..case[2])
end

-- The picture follows the scene, and is gone with it.
game=at(east)
use(game,445)
local hero={sprite=0,dir="right"}
run(game,nil,4)
game.fishing:pose(hero)
T.same({hero.sprite,hero.runTick,hero.shiftX},{188,4,-1},"the rod goes back")
run(game,nil,16)
game.fishing:pose(hero)
T.same({hero.runTick,hero.shiftX},{15,5},"and out over the water")
game.events.thread=nil
hero={sprite=0,dir="right"}
game.fishing:pose(hero)
T.eq(hero.sprite,0,"nothing is left of it on another map")

-- A touch reels in as well, and the field draws the rod.
game=at(east,{[100]={1,1,100},[4]=1})
use(game,445)
run(game,nil,64)
T.same({game:cast()[1].sprite,game:cast()[1].shiftX},{188,5},"the field shows the rod")
local Preferences=require("src.core.game4.Preferences")
local touch=Preferences.touch
Preferences.touch=function(x,y) return x,y end
game:pointer(100,100)
Preferences.touch=touch
run(game)
T.eq(said(game),52,"a touch counts as A")
dismiss(game)
T.eq(game:cast()[1].sprite,0,"and the player as before")

-- Every open map with fish: what comes is what the cartridge lists.
local maps=0
for id,row in pairs(Maps) do
  if type(id)=="number" and row.land then
    local sheet=Wild.table(cart,row.land)
    if sheet.u8(3)>0 then
      maps=maps+1
      T.check(row.tallPartner,row.name.." lets every partner walk along")
      T.same({sheet.u8(3),sheet.u8(4),sheet.u8(5)},id==357 and {100,100,100} or {25,50,75},row.name.." has the usual rates") -- the Safari Zone
    end
  end
end
T.check(maps>=12,"there are maps to fish on")
-- Route 34 at night: Staryu instead of Corsola.
local function catch(rod,roll,at)
  hour=at
  return (Wild.fish(cart,Wild.table(cart,Maps[38].land),rolls(1,roll,1),hour,rod))
end
T.same({catch(2,90,12),catch(2,90,21),catch(3,50,12),catch(3,50,21)},{222,120,222,120},"Staryu comes out at night")
hour=12

-- The battle is on the water and knows about the rod, also deep in a cave.
for _,place in ipairs({{60,700,398,"right"},{99,9,43,"down"}}) do
  for _,hooked in ipairs({true,false}) do
    local g=at(place)
    local b=Battle.new(cart,g.player,129,10,noop)
    g.battle,g.hooked=b,hooked or nil
    local new=Transition.new
    Transition.new=function() return {} end
    b:start(g)
    Transition.new=new
    if hooked then
      T.same({b.fishing,b.terrain,b.tile},{true,7,16},"fished on map "..place[1])
    else T.check(not b.fishing and b.terrain~=7,"met on map "..place[1]) end
    T.eq(g.hooked,nil,"and only once")
    T.eq(g.wild.steps,0,"the steps to the next battle start again")
  end
end

os.date=clock
T.finish()
