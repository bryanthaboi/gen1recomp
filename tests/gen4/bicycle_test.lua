-- Riding the Bicycle with held buttons, from the Bag to Continue. The speeds
-- and tunes are those of player_avatar_movement.c and field_use_item.c.
local T=require("tests.harness").suite("HeartGold Bicycle")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Game=require("src.core.Game4")
local Actors=require("src.core.game4.Actors")
local Audio=require("src.core.game4.Audio")
local Bag=require("src.core.game4.Bag")
local Menu=require("src.core.game4.FieldMenu")
local Profile=require("src.core.game4.Profile")
local SaveCheck=require("src.core.game4.SaveCheck")
local Encoder=require("src.core.SaveSerializer")
local World=require("src.core.game4.World")
local Travel=require("src.core.game4.field.Travel")
local Wild=require("src.core.game4.battle.Wild")
local function noop() end

local function player(map,x,z,sprite)
  local p=Profile.new(sprite or 0,"Ethan")
  p.party={{species=155,level=20,moves={33,43},isStarter=true}}
  p.box,p.starter={},155
  p.map,p.x,p.z,p.dir=map,x,z,"down"
  p.inventory={["450"]=1}
  p.repel=250
  return p
end
local function open(p)
  local game=Game.new()
  game.input:init(true)
  game.log={}
  game.audio={cry=noop,update=noop,ambient=noop,stopEffect=noop,
    play=function(self,map) self.song=type(map)=="number" and map<1000 and self.override or map end,
    effect=function(_,id) game.log[#game.log+1]=id end}
  game.scene={lifting=noop,update=noop,height=function() return 0 end,world={player=p}}
  game.cart,game.world,game.strict=cart,World.new(cart,function() return 100 end),true
  game.dialogue=require("src.core.game4.Dialogue").new(cart)
  game.font=require("src.core.game4.Font").new(cart)
  game.hud=require("src.core.game4.Hud").new(cart,game.font)
  game.player=p
  Profile.prepare(p)
  game:place()
  for _=1,30 do game:update(1/60) end
  assert(not game.events.thread and not game.dialog,"the map opened with a scene")
  return game
end
local function tick(game,n) for _=1,n or 1 do game:update(1/60) end end
local held
local function hold(game,key)
  if held then game.input:keyreleased(held) end
  held=key
  if key then game.input:keypressed(key) end
end
local function heard(game,id)
  for _,v in ipairs(game.log) do if v==id then return true end end
  return false
end
-- The display frames each tile takes until n tiles are done or all is still.
local function tiles(game,n)
  local p,list,last=game.player,{},0
  local x,z=p.x,p.z
  for i=1,200 do
    tick(game)
    if p.x~=x or p.z~=z then
      x,z=p.x,p.z
      list[#list+1],last=i-last,i
      if #list==n then break end
    elseif not n and not game.motion and i>last+3 then break end
  end
  return table.concat(list," ")
end

-- What happens on foot stays as it was: 16 frames a tile, no speeding up.
local p=player(73,471,279)
local game=open(p)
hold(game,"down")
T.eq(tiles(game,4),"17 16 16 16","walking takes eight field updates a tile")
hold(game);tick(game,40)
T.check(game.follower~=nil and game:cast()[2]~=nil,"the partner follows on foot")
T.check(not Encoder.encode(p):find("bike") and not Encoder.encode(p):find("travel"),"nothing about bikes in the save")

-- Opens the menu and the Bag's Key Items and presses A twice on the Bicycle.
local function useBike(game)
  local panel=require("tests.gen4.support.bag"){player=game.player,game=game,items={450},selection=1,pocket=8,cart=cart,
    messages=game.dialogue,audio=game.audio}
  local menu=setmetatable({panel=panel},Menu)
  panel.onClose=function() menu.panel=nil end
  game.menu=menu
  Bag.keypressed(panel,"z")
  local label=panel.actions and game.dialogue:message(10,panel.actions[1])
  Bag.keypressed(panel,"z")
  return label,panel.notice
end

-- Getting on.
game.log={}
local _
local label,notice=useBike(game)
T.eq(label,"USE","the Bag offers to use the Bicycle")
T.eq(notice,nil,"it can be used in Violet City")
T.eq(game.menu,nil,"the Bag and the menu close")
T.check(not p.travel and game.world.ball and game.world.ball.kind=="recall","first the partner goes into its Ball")
tick(game,60)
T.eq(p.travel,"bike","the player rides")
T.eq(Travel.state(p),1,"scripts see the cycling state")
T.eq(game.audio.song,1013,"the Bicycle's tune plays")
T.check(heard(game,1559),"the bell rings")
T.eq(game.follower,nil,"the partner went back into its Ball")
T.eq(#game:cast(),1,"only the rider is drawn")
T.eq(game:cast()[1].sprite,21,"Ethan's riding sprite")
T.eq(p.inventory["450"],1,"the Bicycle stays in the Bag")

-- From a standstill the bike turns on the spot, then gets faster.
p.x,p.z,p.dir=471,275,"up"
tick(game,2)
game.log={}
hold(game,"down")
tick(game)
T.check(p.dir=="down" and not game.motion,"it turns first")
T.eq(tiles(game,8),"18 8 6 4 4 4 4 4","a turn of three field updates, then 6, 4, 3 and 2 a tile")
T.eq(p.bikeSteps,9,"ridden tiles are counted, the ninth has begun")
T.eq(#game:cast(),1,"no partner behind the rider")
T.check(not heard(game,2156),"no footsteps")
-- Letting go: two more tiles, slower each time.
hold(game)
tiles(game,1) -- the tile that was already under way
local from=p.z
local rest=tiles(game)
T.eq(p.z-from,2,"it rolls two tiles on from full speed")
T.eq(rest,"6 8","rolling to a stop takes 3 and 4 field updates")
T.check(not game.motion and not (game.bike and game.bike.moving),"then it stands still")
T.eq(p.bikeSteps,9,"rolling isn't counted")
T.eq(game:cast()[1].runTick,nil,"the feet rest")

-- One tile doesn't roll on, two tiles roll one further.
for n,more in ipairs({0,1}) do
  p.map,p.x,p.z,p.dir=73,471,275,"down"
  game.bike=nil
  hold(game,"down");tick(game,2)
  if n==2 then tiles(game,1) end
  hold(game)
  tiles(game)
  T.eq(p.z-275,n+more,n.." tiles, then "..more.." more")
end

-- Turning while moving keeps the speed.
p.map,p.x,p.z,p.dir=73,470,281,"up"
game.bike=nil
hold(game,"up");tiles(game,4)
local speed=game.bike.speed
hold(game,"right")
tiles(game,2)
T.check(p.dir=="right" and p.x>470,"the bike goes around the corner")
T.eq(speed.."/"..game.bike.speed,"3/3","without slowing down")
hold(game);tiles(game)

-- The next map: the tune ends there, the ride doesn't.
p.map,p.x,p.z,p.dir=73,471,281,"down"
game.bike=nil
hold(game,"down")
tiles(game,8)
T.eq(p.map,36,"rode into Route 32")
T.eq(p.travel,"bike","still riding")
T.eq(game.audio.song,36,"Route 32 plays its own song")
hold(game);tiles(game)

-- Continue: on the Bicycle, with whatever played.
local function continue(game,label)
  local p=game.player
  p.actors=game.world:snapshot(p.map)
  T.check(SaveCheck.check(cart,p,game.world),label..": can be saved")
  local saved=Encoder.decode(Encoder.encode(p))
  p.actors=nil
  T.eq(Profile.refusal(game.world,saved),nil,label..": Continue accepts it")
  return open(saved)
end
local again=continue(game,"on Route 32")
T.eq(again.player.travel,"bike","Continue starts on the Bicycle")
T.eq(again.audio.song,36,"with the song that was playing")
Travel.set(game,nil);Travel.set(game,"bike")
again=continue(game,"with the tune")
T.eq(again.audio.song,1013,"or with the Bicycle's tune")
T.eq(again.follower,nil,"and no partner")
hold(again,"up")
T.check(tiles(again,3)~="","and it can ride on")
hold(again)

-- A battle and back.
game.audio:play("wild");Travel.music(game)
T.eq(game.audio.song,1013,"the tune is back after a battle")

-- Getting off.
label,notice=useBike(game)
T.eq(label,"WALK","the Bag offers to walk")
T.check(notice==nil and p.travel==nil and p.song==nil,"back on foot")
T.eq(game.audio.song,36,"the map's song is back")
T.eq(game:cast()[1].sprite,Actors.male,"Ethan walks again")
T.eq(game.follower,nil,"the partner waits for the first step")
hold(game,"up");tiles(game,1);hold(game);tick(game,40)
T.check(game.follower~=nil and game:cast()[2]~=nil,"and comes out")

-- Through a door the ride ends.
p=player(73,487,237,Actors.female)
game=open(p)
useBike(game)
T.eq(game:cast()[1].sprite,98,"Lyra's riding sprite")
hold(game,"up")
for _=1,1200 do tick(game);if p.map~=73 and not game.motion then break end end
hold(game)
T.eq(p.map,110,"rode into Sprout Tower")
T.check(p.travel==nil and p.song==nil,"and stands there on foot")
T.eq(game.audio.song,110,"with the tower's music")
for _=1,200 do if not game.events.thread and not game.dialog then break end;tick(game) end
_,notice=useBike(game)
T.check(notice and notice:find("Oak",1,true),"Oak's words inside")
T.eq(p.travel,nil,"no riding indoors")
game.menu=nil

-- Rolling never goes through a door by itself.
p=player(73,487,237)
game=open(p)
useBike(game)
for z=236,231,-1 do
  p.map,p.x,p.z,p.dir=73,487,z,"up"
  game.bike={speed=3,phase=0,beat=0,moving=true}
  hold(game);tiles(game)
  if p.map~=73 then break end
end
T.check(p.map==73 and not game.motion,"rolling stops in front of the door")

-- Other refusals, in the original's order.
p=player(73,471,279)
game=open(p)
p.flags["2401"],p.flags["2409"]=true,true
_,notice=useBike(game)
T.check(notice and notice:find("someone with you",1,true),"not with someone along")
p.flags["2401"]=nil
_,notice=useBike(game)
T.check(notice and notice:find("doing that now",1,true),"not in the Rocket disguise")
p.flags["2409"]=nil
local tile=game.world.tile
for _,kind in ipairs({3,164}) do
  game.world.tile=function() return kind end
  _,notice=useBike(game)
  T.check(notice and notice:find("Oak",1,true) and not p.travel,"not on tile "..kind)
end
game.world.tile=tile
game.menu=nil

-- A wall stops it. The next map's script warp lands on foot indoors.
useBike(game)
game.world.step=function() end
game.log={}
game.bike={speed=3,phase=5,beat=1,moving=true}
hold(game,"down");tick(game,2)
T.check(heard(game,"bump") and game.bike.speed==0,"a bump takes all the speed")
hold(game);tick(game,60)
game.world.step=nil
T.check(not game.motion and p.x==471,"and it stays there")
p.map,p.x,p.z=110,15,27
game:place()
T.check(p.travel==nil and game.audio.override==nil,"a script warp indoors ends the ride")

-- A ledge.
p=player(36,469,335)
game=open(p)
useBike(game)
p.dir="down"
hold(game,"down")
for _=1,200 do tick(game);if p.z>=339 then break end end
T.eq(p.z,339,"the bike jumps the ledge on Route 32")
T.check(p.travel=="bike","and rides on")
hold(game);tiles(game)

-- Wild Pokémon notice a rider more often.
p=player(36,465,290)
game=open(p)
p.travel="bike"
game.wild={steps=9,turns=0,dir="right"}
p.x,p.z,p.dir=474,290,"right"
local context=Wild.step(game,false)
T.eq(context.bike,true,"the encounter roll knows about the bike")
local function chance(context)
  local n=0
  for first=1,100 do
    local rolls,i={first,1,1,1},0
    local bank={u8=function(o) return o==0 and 100 or 5 end,u16=function() return 19 end}
    if Wild.roll(cart,bank,function() i=i+1;return rolls[i] or 1 end,12,context) then n=n+1 end
  end
  return n
end
T.eq(chance({}),20,"20 in 100 walking")
T.eq(chance({running=true}),40,"40 running")
T.eq(chance({bike=true}),70,"70 riding")

-- The Bike Shop calls after 1024 ridden tiles.
p.bikeSteps=1022
Travel.pace(game)
T.eq(p.calls["2"],nil,"no call after 1023")
Travel.pace(game)
T.eq(p.calls["2"],1,"a call after 1024")
p.calls["2"],p.flags["2436"]=nil,true
Travel.pace(game)
T.check(p.calls["2"]==nil and p.bikeSteps==1024,"only once")

-- The whole way: walk from the Pokémon Center to the Bike Shop, say yes twice,
-- leave through the door, save, and ride the shop's Bicycle to Route 34.
local Run=require("tests.gen4.support.field_run")
local r=Run.new(cart,require("tests.gen4.support.goldenrod_save")(Actors.female,155))
T.eq(r:count(450),0,"no Bicycle before the shop")
r:walk(182,8,7,"up")
T.check(r:count(450)==1 and r:flag(0x89),"the shop's own script hands over the Bicycle")
r:walk(76,370,376)
T.eq(r.p.map,76,"back in Goldenrod City")
game=open(Encoder.decode(r:save()))
p=game.player
label,notice=useBike(game)
T.check(label=="USE" and not notice and p.travel=="bike","Lyra gets on outside the shop")
local route=loadfile("tests/gen4/world_test.lua")("tests.gen4.world_test")
local way=route(game.world,{map=p.map,x=p.x,z=p.z,y=p.y},{map=38,x=360,z=392},true)
-- Each next direction is held as soon as the tile before it has begun.
local began=game.time
for _,dir in ipairs(way) do
  hold(game,dir)
  local last=game.motion
  for _=1,60 do tick(game);if game.motion and game.motion~=last then break end end
  if game.battle or game.dialog or not game.motion then break end
end
hold(game)
T.check(p.map==38 and p.travel=="bike",("rides to Route 34, not %d,%d on %d"):format(p.x,p.z,p.map))
T.check(game.time-began<#way*8/30*0.5,"in less than half the time of walking")
tiles(game)
again=continue(game,"on Route 34")
T.check(again.player.travel=="bike" and again:cast()[1].sprite==98,"and Continue finds Lyra on the Bicycle")

-- Saves that make no sense.
for _,row in ipairs({{110,"bike",1013},{73,"boat",1013},{73,nil,1013},{73,"bike",5},{73,true}}) do
  local odd={map=row[1],travel=row[2],song=row[3],bikeSteps=-3}
  Travel.prepare(odd)
  T.check((odd.travel==nil or row[1]==73 and row[2]=="bike") and odd.song==nil and odd.bikeSteps==nil,
    "repairs "..row[1].."/"..tostring(row[2]).."/"..tostring(row[3]))
end

-- The pictures: five kinds of pose in each direction, from the cartridge.
local actors=Actors.new(cart)
for _,sprite in ipairs({21,98}) do
  for _,dir in ipairs({"up","down","left","right"}) do
    local seen,n={},0
    for i=0,15 do
      local pose=actors:frame(sprite,dir,0,i)
      T.check(pose.width==32 and pose.height==32,"32x32")
      if not seen[pose.rgba] then seen[pose.rgba]=true;n=n+1 end
    end
    T.check(n>=2,"the feet move, "..sprite.." "..dir)
    T.check(actors:frame(sprite,dir,0)~=nil and actors:frame(sprite,dir,1)~=nil,"standing "..sprite.." "..dir)
    T.eq(actors:frame(sprite,dir,0,16),actors:frame(sprite,dir,0,0),"the feet go round")
  end
end

-- The real player: the tune replaces maps, never named songs.
local real=setmetatable({source=true,archive={},override=1013},{__index=Audio})
local asked
local Sequence=require("src.core.game4.audio.Sequence")
local make=Sequence.new
Sequence.new=function(_,id) asked=id;error("silent") end
local say=print
print=noop
real:play(73);T.eq(asked,1013,"a map plays the tune while riding")
real:play("wild");T.eq(asked,1116,"battles keep their music")
real:play(1183);T.eq(asked,1183,"so do script songs")
real.theme=function(map) return map==112 and 1094 or nil end
real:play(112);T.eq(asked,1013,"the tune comes before a song of the story")
real.override=nil
real:play(112);T.eq(asked,1094,"on foot the story's song replaces the map's")
real:play("wild");T.eq(asked,1116,"but not that of a battle")
real:play(73);T.eq(asked,1020,"on foot the map plays its own")
real.theme=nil
real:play(73);T.eq(asked,1020,"with or without a story")
Sequence.new,print=make,say
T.finish()
