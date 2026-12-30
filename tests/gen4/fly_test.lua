-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/fly_test.lua
-- Moves used from the party menu: what the menu offers and refuses, Fly from
-- the map to the landing, Dig, Teleport, Sweet Scent, Softboiled, and the
-- flags of the towns that have been visited.
local T=require("tests.harness").suite("HeartGold Fly and field moves")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Game=require("src.core.Game4")
local Actors=require("src.core.game4.Actors")
local Maps=require("src.core.game4.Maps")
local Menu=require("src.core.game4.FieldMenu")
local MenuMoves=require("src.core.game4.field.MenuMoves")
local Party=require("src.core.game4.Party")
local Profile=require("src.core.game4.Profile")
local SaveData=require("src.core.SaveData")
local Spawns=require("src.core.game4.field.Spawns")
local SweetScent=require("src.core.game4.field.SweetScent")
local World=require("src.core.game4.World")
local Run=require("tests.gen4.support.field_run")
local function noop() end

local fly,surf,strength,smash,flash,teleport,dig,scent=19,57,70,249,148,100,91,230
local badges={["0"]=true,["1"]=true,["2"]=true,["3"]=true,["4"]=true}
local function player(map,x,z,dir,moves,sprite)
  local p=Profile.new(sprite or 0,"Ethan")
  p.party={{species=16,level=20,moves=moves or {fly,33}},{species=158,level=20,moves={10,fly},isStarter=true}}
  p.box,p.starter,p.dex={},158,true
  p.map,p.x,p.z,p.dir=map,x,z,dir or "down"
  p.badgeSet={}
  for id in pairs(badges) do p.badgeSet[id]=true end
  p.badges=5
  -- New Bark Town, so that nothing is worked out for an old save.
  p.flags={[tostring(0x9BB)]=true}
  p.repel=250
  return p
end
local function open(p,random)
  local game=Game.new()
  game.input:init(true)
  game.log,game.cries,game.said={},{},{}
  game.audio={update=noop,ambient=noop,stopEffect=noop,
    cry=function(_,id) game.cries[#game.cries+1]=id end,
    play=function(self,map) self.song=map end,
    effect=function(_,id) game.log[#game.log+1]=id end}
  game.scene={lifting=noop,update=noop,height=function() return 0 end,world={player=p}}
  game.cart,game.world,game.strict=cart,World.new(cart,random or function() return 100 end),true
  game.world:setPlayer(p)
  game.dialogue=require("src.core.game4.Dialogue").new(cart)
  game.font=require("src.core.game4.Font").new(cart)
  game.hud=require("src.core.game4.Hud").new(cart,game.font)
  function game.onMessage(_,bank,id) game.said[#game.said+1]=bank.."/"..id end
  function game.startBattle(_,...) game.fight={...} end
  game.player=p
  Profile.prepare(p)
  game:place()
  for _=1,30 do game:update(1/60) end
  assert(not game.events.thread and not game.dialog,"the map opened with a scene")
  return game
end
local function tick(game,n) for _=1,n or 1 do game:update(1/60) end end
local function heard(game,id)
  for _,v in ipairs(game.log) do if v==id then return true end end
  return false
end
local function said(game,line)
  for _,v in ipairs(game.said) do if v==line then return true end end
  return false
end
-- The party as the menu opens it, with the actions of one Pokémon.
local function choose(game,slot)
  -- Menu.new draws its icons, which needs a screen.
  local menu=setmetatable({time=0,icons={},cursor=2},Menu)
  game.menu=menu
  local party
  party=Party.new(cart,game.player,function() menu.panel=nil end)
  party.audio,party.game,menu.panel=game.audio,game,party
  party.cursor=slot or 1
  party:keypressed("z")
  return party
end
-- Uses the move in that place of its field moves. Returns the party.
local function use(game,slot,n)
  local party=choose(game,slot)
  party.choice=4+(n or 1)
  party:keypressed("z")
  return party
end
-- Until nothing moves. Returns the updates it took.
local function finish(game,most)
  for i=1,most or 2400 do
    if not game.motion and not game.events.thread then return i end
    if game.dialog then game.textTime=1e7;game:advance("z") end
    tick(game)
  end
  error("The scene does not end")
end

-- The menu.
do
  local game=open(player(60,695,397,"down",{fly,dig,scent,teleport}))
  local party=choose(game)
  T.eq(#party.buttons,8,"four actions and four moves")
  T.eq(party.buttons[4][5],135,"Quit stays the fourth")
  local want={{0,16},{0,48},{0,80},{0,112}}
  for i,move in ipairs({fly,dig,scent,teleport}) do
    local b=party.buttons[4+i]
    T.eq(b.field.move,move,"in the order it knows them, "..i)
    T.check(b[1]==want[i][1] and b[2]==want[i][2] and b[3]==128 and b[4]==32,"place of button "..i)
    local text=game.dialogue:message(300,b[5],{game.dialogue:message(750,move)})
    T.check(text and text:upper():find(game.dialogue:message(750,move):upper(),1,true),"label of "..tostring(text))
  end
  party:keypressed("left")
  T.eq(party.choice,5,"left goes to the moves")
  party:keypressed("up")
  T.eq(party.choice,8,"up goes around")
  party:keypressed("left")
  T.eq(party.choice,3,"and back to Item")
  party:keypressed("down");party:keypressed("down")
  T.eq(party.choice,1,"past Quit to Summary")
  party:mousepressed(20,60,1)
  T.check(not party.buttons,"a move can be tapped")
  for i=1,#want do
    local moves={}
    for k=1,i do moves[k]=({fly,dig,scent,teleport})[k] end
    game.player.party[1].moves=moves
    local list=choose(game).buttons
    for from,to in ipairs(list.pad) do
      for d=1,3 do T.check(to[d]==nil or list[to[d]]~=nil,"D-pad with "..i.." moves, from "..from) end
    end
  end
  game.player.party[1].moves={33}
  T.eq(#choose(game).buttons,4,"without field moves nothing changes")
  game.player.party[1].moves,game.player.party[1].egg={fly},true
  T.eq(#choose(game).buttons,3,"an Egg is only looked at and moved around")
end

-- Refusals, in the order of the original.
do
  local function refused(note,id,p,move,change)
    local game=open(p)
    if change then change(p,game) end
    for i,field in ipairs(MenuMoves.of(p.party[1])) do
      if field.move==move then
        T.eq(MenuMoves.refusal(game,field),id,note)
        if id then
          local party=use(game,1,i)
          T.eq(party.notice,id,note..": the menu says so")
          T.check(game.dialogue:message(300,id),note..": there is a text")
          party:keypressed("z")
          T.check(not party.notice and not party.buttons and game.menu,note..": back to the party")
        end
      end
    end
  end
  local function town(moves) return player(60,695,397,"down",moves) end
  refused("Fly without the Badge",77,town(),fly,function(p) p.badgeSet["4"]=nil end)
  refused("Fly indoors",101,player(63,5,7),fly)
  refused("Fly without the Badge, indoors",77,player(63,5,7),fly,function(p) p.badgeSet["4"]=nil end)
  refused("Fly with an escort",180,town(),fly,function(p) p.flags["2401"]=true end)
  refused("Fly in the Rocket costume",181,town(),fly,function(p) p.flags["2409"]=true end)
  refused("Fly out of the Safari Zone",101,town(),fly,function(p) p.flags["2407"]=true end)
  refused("Fly outdoors",nil,town(),fly)
  refused("Teleport in town",101,town({teleport}),teleport)
  refused("Teleport with an escort",180,player(33,650,397,"left",{teleport}),teleport,function(p) p.flags["2401"]=true end)
  refused("Dig outdoors",101,town({dig}),dig)
  refused("Surf on land",101,town({surf}),surf)
  refused("Surf without the Badge",77,town({surf}),surf,function(p) p.badgeSet["3"]=nil end)
  refused("Surf on the water",100,town({surf}),surf,function(p) p.travel="surf" end)
  refused("Strength at nothing",101,town({strength}),strength)
  refused("Rock Smash at nothing",101,town({smash}),smash)
  refused("Waterfall on land, before the Badge",101,town({127}),127)
  refused("Whirlpool on land, before the Badge",101,town({250}),250)
  refused("Rock Climb without the Badge",77,town({431}),431)
  refused("Flash in the light",101,town({flash}),flash)
  refused("Sweet Scent anywhere",nil,town({scent}),scent)
  refused("Cut at nothing",101,town({15}),15)
  refused("Headbutt at nothing",101,town({29}),29)
end

-- Fly: over the map to the landing, with and without the partner outside.
local function chooseTown(game,map)
  local screen=game.menu
  T.check(game.fieldPanel and screen.destination,"the town map opens")
  for _=1,30 do screen:update(1/30) end
  for _,town in ipairs(screen.towns) do
    if town.map==map then screen.x,screen.y=town.x,town.y+2 end
  end
  screen:keypressed("z")
  if not screen.menu then return false end
  screen:keypressed("z")
  for _=1,60 do if game.menu==screen then screen:update(1/30) end end
  return true
end
do
  local game=open(player(60,695,397))
  local p=game.player
  use(game)
  local screen=game.menu
  T.eq(screen.x..","..screen.y,"21,14","the cursor starts on New Bark Town")
  T.eq(screen:destination().map,60,"which is a town to fly to")
  screen:keypressed("x")
  T.check(not screen.menu,"no input while it fades in")
  for _=1,30 do screen:update(1/30) end
  T.check(not chooseTown(game,73),"Violet City hasn't been visited")
  screen:keypressed("z")
  screen.x,screen.y=21,14
  screen:keypressed("z")
  T.check(screen.menu,"A asks")
  screen:keypressed("down");screen:keypressed("z")
  for _=1,20 do screen:update(1/30) end
  T.check(not screen.menu and game.menu==screen,"Quit keeps the map open")
  screen:keypressed("x")
  for _=1,20 do if game.menu==screen then screen:update(1/30) end end
  T.check(getmetatable(game.menu)==Menu and game.menu.panel,"B goes back to the party")
  T.check(not game.motion and p.map==60,"and nobody flies")

  -- The cursor moves a cell in two updates and scrolls near the edges.
  use(game)
  screen=game.menu
  for _=1,10 do screen:update(1/30) end
  screen:keypressed("left")
  screen:update(1/30)
  T.eq(screen.x,21,"half a step")
  screen:update(1/30)
  T.eq(screen.x,20,"one cell")
  for _=1,60 do screen:keypressed("left");screen:update(1/30) end
  T.eq(screen.x,2,"the west end")
  T.eq(screen.left,1,"the map has scrolled with it")
  for _=1,90 do screen:keypressed("right");screen:update(1/30) end
  T.eq(screen.x,25,"Kanto is out of reach")
  for _=1,60 do screen:keypressed("down");screen:update(1/30) end
  T.eq(screen.y,17,"the south end")
end

-- A town of Kanto to fly from, whichever of them are open.
local function elsewhere(map)
  for _,spawn in ipairs(Spawns) do
    local land=spawn.land
    if spawn.fly and Maps[land.map] and Maps[land.map].kanto and land.map~=map and land.map~=58 and land.map~=30 then
      return land
    end
  end
end
local landed=0
for id,spawn in ipairs(Spawns) do
  local land=spawn.land
  if spawn.fly and Maps[land.map] then
    for slot=1,2 do
      -- Fly stays on its side of Indigo Plateau (58, and 30 in front of it).
      local kanto=Maps[land.map].kanto and land.map~=58 and land.map~=30
      local from=kanto and elsewhere(land.map) or Spawns[land.map==73 and 1 or 3].land
      local p=player(from.map,from.x,from.z)
      p.flags[tostring(spawn.flag)]=true
      -- The map asks for another flag at the Frontier, which its gate sets.
      if land.map==411 then p.flags[tostring(0x9B0+27)]=true end
      if id%2==0 then p.sprite=Actors.female end
      local game=open(p)
      p=game.player
      local label=Maps[land.map].name.." with "..slot..": "
      if from.map==73 and slot==1 then
        -- One step brings the partner out.
        game.follower={x=p.x,z=p.z-1,dir="down",species=16}
      end
      local partner=slot==1 and game:followerVisible()
      use(game,slot)
      T.check(chooseTown(game,land.map),label.."can be chosen")
      T.check(not game.menu and game.motion,label.."the flight begins")
      local before=p.map
      for _=1,40 do tick(game) end
      T.eq(p.map,before,label.."not at once")
      local ticks=finish(game)
      T.check(p.map==land.map and p.x==land.x and p.z==land.z and p.dir=="down",label.."lands in front of the Center")
      T.check(game.world:canStand(p.map,p.x,p.z),label.."on ground")
      T.check(not p.travel and not p.hidden and not game.shade and not game.follower,label.."and stands there")
      T.check(p.ropeExit.map==spawn.special.map and p.ropeExit.x==spawn.special.x,label.."the way out leads here now")
      T.check(game.cries[1]==p.party[slot].species,label.."its cry")
      T.check(ticks>200,label.."the flight and the landing take their time, "..ticks)
      T.check(heard(game,1608),label.."the sound of the wings")
      if partner then T.eq(p.party[1].mood,1,label.."the partner likes to fly") end
      -- The player can walk away, and the save is good.
      local left=false
      for _,dir in ipairs({"down","left","right","up"}) do left=left or game.world:step(p.map,p.x,p.z,dir,p.starter)~=nil end
      T.check(left,label.."and can go on")
      p.actors=game.world:snapshot(p.map)
      T.eq(Profile.refusal(game.world,SaveData.decode(SaveData.encode(p))),nil,label.."it can be saved")
      p.actors=nil
      landed=landed+1
    end
  end
end
T.check(landed>=12,"every open town, "..landed)

-- The flags. A first visit by a warp, over the edge of a map, and old saves.
do
  local r=Run.new(cart,player(33,650,397,"right"))
  r.p.flags={}
  T.check(not r:flag(0x9B0+11),"nothing yet")
  r:walk(60,672,397)
  T.check(r:flag(0x9B0+11),"New Bark Town over the map edge")
  -- Straight into Goldenrod, as a warp from a building would.
  local p=player(33,650,397)
  p.flags,p.badgeSet={},{}
  local game=open(p)
  T.check(p.flags[tostring(0x9BB)] and not p.flags[tostring(0x9BC+1)],"a save from before knows what it must have passed")
  p.map,p.x,p.z=74,410,461
  game:place()
  T.check(p.flags[tostring(0x9B0+14)] and not p.flags[tostring(0x9B0+16)],"Azalea Town by a warp")
  -- Someone with four Badges.
  p=player(63,5,7)
  p.flags,p.badgeSet={},{["0"]=true,["1"]=true,["2"]=true,["3"]=true}
  open(p)
  for _,town in ipairs({11,12,13,14,16,18}) do T.check(p.flags[tostring(0x9B0+town)],"an old save has been to "..town) end
  for _,town in ipairs({15,17,19,20,21,22,30,31}) do T.check(not p.flags[tostring(0x9B0+town)],"and not to "..town) end
  -- Only once: a Badge earned later says nothing any more.
  p=player(63,5,7)
  p.flags,p.badgeSet={[tostring(0x9BB)]=true},{["0"]=true,["1"]=true,["2"]=true,["3"]=true}
  open(p)
  T.check(not p.flags[tostring(0x9B0+18)],"the step is taken once")
end

-- Dig out of Union Cave and Teleport to the last Center.
do
  for _,surfing in ipairs({false,true}) do
    local p=player(99,20,20,"down",{dig})
    local w=World.new(cart)
    for x=0,63 do for z=0,63 do if w:canStand(99,x,z) then p.x,p.z=x,z end end end
    p.ropeExit={map=36,x=459,z=422}
    local exit
    for x=440,480 do for z=400,440 do if w:canStand(36,x,z) then exit={x=x,z=z} end end end
    p.ropeExit.x,p.ropeExit.z=exit.x,exit.z
    local game=open(p)
    if surfing then p.travel="surf" end
    local party=choose(game)
    T.eq(MenuMoves.refusal(game,party.buttons[5].field),nil,"Dig in a cave")
    party.choice=5;party:keypressed("z")
    T.check(not game.menu and game.motion,"Dig starts at once")
    finish(game)
    T.check(p.map==36 and p.x==exit.x and p.z==exit.z and p.dir=="down","Dig leads out")
    T.check(heard(game,1538) and heard(game,1574)==not surfing,"with earth flying, but not on the water")
    T.check(not game.shade and not p.travel,"and the picture is back")
  end
  -- The Escape Rope goes the same way, without the banner and the earth.
  local cave=open(player(99,26,41,"down"))
  require("src.core.game4.field.Escape").rope(cave,{map=60,x=695,z=397,dir="down"})
  finish(cave)
  T.check(cave.player.map==60 and cave.player.x==695 and cave.player.z==397,"the Escape Rope leads out")
  T.check(heard(cave,1538) and not heard(cave,1574) and not cave.shade,"with the sound of Dig alone")
  local p=player(33,650,397,"left",{teleport})
  p.spawn,p.flags["2407"]=3,nil
  local game=open(p)
  use(game)
  finish(game)
  T.check(p.map==73 and p.x==497 and p.z==272,"Teleport to Violet City")
  T.check(heard(game,1613) and not heard(game,1538),"with its own sound")
  T.eq(p.ropeExit.map,73,"and the way out leads there")
end

-- Sweet Scent.
do
  local w=World.new(cart)
  local grass
  for x=640,671 do for z=384,415 do
    if (w:tile(33,x,z) or 0)%256==2 and w:canStand(33,x,z) then grass={x=x,z=z} end
  end end
  local p=player(33,grass.x,grass.z,"left",{scent})
  p.level=20
  local game=open(p,function(a,b) return b and a or 1 end)
  use(game)
  finish(game)
  T.check(game.fight and game.fight[1]>0 and game.fight[2]>0,"a wild Pokémon comes, Repel or not")
  T.check(heard(game,1607) and not said(game,"40/0"),"after the scent")
  T.eq(game.wild.steps,0,"the next steps are safe")
  p=player(60,695,397,"down",{scent})
  game=open(p)
  use(game)
  local lines=#game.said
  finish(game)
  T.check(not game.fight and #game.said>lines,"in town nothing comes")
  -- Every roll makes a Pokémon, and Raikou comes first.
  p=player(33,grass.x,grass.z,"left",{scent})
  game=open(p,math.random)
  local seen={}
  for _=1,300 do
    local species,level=SweetScent.encounter(game)
    T.check(species and level>0,"always something")
    seen[species]=true
  end
  local kinds=0
  for _ in pairs(seen) do kinds=kinds+1 end
  T.check(kinds>=2,"the usual ones, "..kinds)
  local Roamer=require("src.core.game4.field.Roamer")
  local atMap=Roamer.atMap
  Roamer.atMap=function() return {{id=0,record={species=243,level=40}}} end
  for coin,raikou in ipairs({false,true}) do
    game.world.random=function(n) return n==2 and coin or 1 end
    p.repel=100
    T.eq(SweetScent.encounter(game)==243,raikou,"a roaming Pokémon comes half of the time, coin "..coin)
  end
  Roamer.atMap=atMap
end

-- Softboiled and Milk Drink.
do
  local p=player(60,695,397,"down",{135,208})
  p.party[1].species,p.party[1].level=113,50
  local game=open(p)
  local party=use(game)
  local from,to=party.mons[1],party.mons[2]
  T.check(party.healer==1 and game.menu,"it asks for whom")
  local function on(slot) party.cursor=slot;party:keypressed("z") end
  on(1)
  T.eq(party.notice,120,"not for itself")
  party:keypressed("z")
  T.eq(party.healer,1,"and asks again")
  on(2)
  T.eq(party.notice,120,"nor for someone in good health")
  party:keypressed("z")
  to.hp,p.party[2].hp=1,1
  local fifth=math.floor(from.maxHp/5)
  local amount=math.min(fifth,to.maxHp-1)
  on(2)
  for _=1,2*amount+2 do party:update(1/30) end
  T.eq(p.party[1].hp,from.maxHp-amount,"it gives a fifth of its HP")
  T.eq(p.party[2].hp,1+amount,"to the other")
  T.check(type(party.notice)=="string" and party.notice:find(tostring(amount),1,true),"and says how much: "..tostring(party.notice))
  party:keypressed("z")
  T.check(not party.healer and not party.buttons,"then back to the party")
  from.hp,p.party[1].hp=fifth,fifth
  party.cursor=1;party:keypressed("z");party.choice=6;party:keypressed("z")
  T.eq(party.notice,127,"too weak to give any")
end

-- Scripts from the menu show the banner, and op 180 flies for a script.
do
  local p=player(60,695,397,"down",{surf})
  local w=World.new(cart)
  local shore
  for x=672,703 do for z=384,415 do
    if not shore and w:canStand(60,x,z) and w:canSurf(60,x,z,"right") then shore={x=x,z=z} end
  end end
  if T.check(shore,"New Bark Town has a shore") then
    p.x,p.z,p.dir=shore.x,shore.z,"right"
    local game=open(p)
    use(game)
    T.check(not game.menu and game.events.thread,"Surf runs its script")
    local banner=false
    for _=1,1200 do
      if not game.events.thread and not game.motion then break end
      if game.dialog then game.textTime=1e7;game:advance("z") end
      banner=banner or game.motion and game.motion.pictures and game.motion.pictures[1]~=nil
      tick(game)
    end
    T.check(banner,"with the banner of the move")
    T.eq(p.travel,"surf","and the player is on the water")
  end
  local ops=require("src.core.game4.field.ops.Index").ops
  T.check(ops[180] and ops[183],"the two commands exist")
  p=player(60,695,397)
  local game=open(p)
  game.events.id=0
  game.events.thread=coroutine.create(function()
    ops[180].run({game=game,p=p,get=function(_,v) return v end},73,497,272)
  end)
  finish(game)
  T.check(p.map==73 and p.x==497 and p.z==272,"FlyWarp lands")
end
T.finish()
