-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/whirlpool_test.lua
-- Whirlpool in the field: what the A button and the party menu say, every pool
-- from every side, and the timing of Task_Whirlpool in player_avatar_actions.c
-- with held buttons. The Dragon's Den is opened for this test.
local T=require("tests.harness").suite("HeartGold Whirlpool")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for _,id in ipairs({125,253,288}) do Maps[id]=Maps.all[id] end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Game=require("src.core.Game4")
local MenuMoves=require("src.core.game4.field.MenuMoves")
local Profile=require("src.core.game4.Profile")
local World=require("src.core.game4.World")
local check,eq=T.check,T.eq
local function noop() end
local SEA,DEN,WHIRLPOOL,GLACIER,SPLASH=95,253,250,6,1612

local function open(map,x,z,dir,moves,change)
  local p=Profile.new(0,"Ethan")
  p.party={{species=155,level=20,moves={33,43},isStarter=true},{species=158,level=20,moves=moves or {57,WHIRLPOOL}}}
  p.box,p.starter,p.repel,p.travel={},155,250,"surf"
  p.badges,p.badgeSet=0,{}
  p.map,p.x,p.z,p.dir=map,x,z,dir
  for badge=0,GLACIER do Profile.giveBadge(p,badge) end
  if change then change(p) end
  local game=Game.new()
  game.input:init(true)
  game.log,game.said={},{}
  game.audio={update=noop,ambient=noop,stopEffect=noop,cry=noop,play=noop,
    effect=function(_,id) game.log[#game.log+1]=id end}
  game.scene={lifting=noop,update=noop,height=function() return 0 end}
  game.cart,game.world,game.strict=cart,World.new(cart,function() return 100 end),true
  game.world:setPlayer(p)
  game.dialogue=require("src.core.game4.Dialogue").new(cart)
  game.font=require("src.core.game4.Font").new(cart)
  game.hud=require("src.core.game4.Hud").new(cart,game.font)
  function game.onMessage(_,bank,id,text) game.said[#game.said+1]=bank.."/"..id;game.text=text end
  game.player=p
  Profile.prepare(p)
  game:place()
  for _=1,30 do game:update(1/60) end
  assert(p.travel=="surf" and not game.events.thread and not game.dialog,"not on the water")
  return game
end
local function press(game,key)
  game.input:keypressed(key);game:update(1/60);game.input:keyreleased(key);game:update(1/60)
end
local function said(game) return table.concat(game.said," ") end
local function count(game,id)
  local n=0
  for _,v in ipairs(game.log) do if v==id then n=n+1 end end
  return n
end
-- Until the messages and the scene are over. answer is for the question.
local function finish(game,answer)
  for _=1,2000 do
    if game.dialog then
      if not game:isPrinting() then press(game,game.prompt and answer or "z") else game:update(1/60) end
    elseif game.events.thread or game.motion then game:update(1/60)
    else return end
  end
  error("the scene did not end")
end

-- 1. What A says in front of a pool.
do
  local game=open(DEN,14,39,"up")
  press(game,"z")
  check(said(game)=="211/29" and game.prompt~=nil,"A asks about Whirlpool")
  finish(game,"x")
  check(said(game)=="211/29" and game.player.z==39 and not game.motion,"No leaves the player where they are")
  for _,case in ipairs({
      {"without the Badge",nil,function(p) p.badgeSet[tostring(GLACIER)]=nil end},
      {"without the move",{57,33}},
      {"with an Egg that would know it",nil,function(p) p.party[2].egg=true end}}) do
    game=open(DEN,14,39,"up",case[2],case[3])
    press(game,"z")
    check(said(game)=="211/31" and not game.prompt,"only a look at it "..case[1])
    finish(game,"x")
    eq(game.player.z,39,"and no way in "..case[1])
  end
  game=open(DEN,14,39,"up")
  local p=game.player
  check(not game.world:step(p.map,p.x,p.z,"up",true,nil,{y=p.y,travel="surf"}),"nobody swims into it")
  press(game,"up")
  check(p.z==39 and said(game)=="","walking on only bumps")
end

-- 2. The party menu.
do
  local game=open(DEN,14,39,"up")
  local p=game.player
  local field=MenuMoves.of(p.party[2])[2]
  eq(field.move,WHIRLPOOL,"the menu offers it")
  eq(MenuMoves.refusal(game,field),nil,"in front of a pool")
  p.dir="down";eq(MenuMoves.refusal(game,field),101,"not on open water");p.dir="up"
  p.travel=nil;eq(MenuMoves.refusal(game,field),101,"not on land");p.travel="surf"
  p.badgeSet[tostring(GLACIER)]=nil;eq(MenuMoves.refusal(game,field),77,"not without the Badge")
  p.badgeSet[tostring(GLACIER)]=true
  MenuMoves.use(game,field,2)
  finish(game)
  check(said(game)=="211/30" and p.x==14 and p.z==35,"without a question it goes ahead")
end

-- 3. The crossing itself, update by update.
do
  local game=open(DEN,14,39,"up")
  local p,world=game.player,game.world
  press(game,"z")
  while game.prompt==nil or game:isPrinting() do game:update(1/60) end
  press(game,"z")
  while not game.dialog or game:isPrinting() do game:update(1/60) end
  check(said(game)=="211/29 211/30" and game.text:find("used Whirlpool",1,true),"somebody uses Whirlpool")
  while game.dialog do press(game,"z") end
  local waited=0
  while not world.effect do
    game:update(1/30);waited=waited+1
    assert(waited<200,"no foam")
    if not world.effect then eq(p.z,39,"nobody moves during the banner") end
  end
  check(waited>30,"the banner comes first: "..waited)
  local foam=world.effect
  eq(foam.archive.." "..foam.model.." "..foam.clips[1].." "..foam.dir,"a/1/3/4 16 15 up","foam that faces the way of the player")
  check(foam.x==14*16+8 and foam.z==39*16+8 and p.z==39,"around the player")
  local ticks,still,last,where=0,true,p.z,{}
  while world.effect do
    game:update(1/30)
    if world.effect then
      ticks=ticks+1
      if world.effect.z~=p.z*16+8 or p.x~=14 or p.travel~="surf" or not game.motion then still=false end
      if p.z==math.floor(p.z) then where[#where+1]=ticks..":"..p.z end
      if math.abs(last-p.z-1/32)>1e-9 and ticks<=128 then still=false end
      last=p.z
    end
    assert(ticks<400,"the crossing never ends")
  end
  check(still,"the foam goes along, at one even pace")
  eq(table.concat(where," "),"32:38 64:37 96:36 128:35","thirty-two updates a tile, without a stop")
  eq(count(game,SPLASH),1,"one splash")
  finish(game)
  check(p.x==14 and p.z==35 and p.travel=="surf" and p.dir=="up","through to the other side")
  press(game,"down")
  for _=1,20 do game:update(1/60) end
  eq(p.z,35,"and it closes again")
end

-- 4. Every pool on the open maps, from every side it can be reached from.
for _,case in ipairs({{SEA,36,"Route 41"},{DEN,9,"the Dragon's Den"}}) do
  local map,world=case[1],World.new(cart,function() return 100 end)
  world:renderCell(map,0,0)
  local matrix,pools=world.matrices[Maps[map].matrix],0
  local entries={}
  for x=0,matrix.width*32-1 do for z=0,matrix.height*32-1 do
    local cell=world:cell(map,x,z)
    if cell and cell.map==map and (world:tile(map,x,z) or 0)%256==17 then
      pools=pools+1
      for dir,d in pairs({up={0,-1},down={0,1},left={-1,0},right={1,0}}) do
        local fx,fz=x-d[1],z-d[2]
        if (world:tile(map,fx,fz) or 17)%256~=17 and world:canStand(map,fx,fz,nil,{travel="surf"}) then
          entries[#entries+1]={fx,fz,dir,d}
        end
      end
    end
  end end
  eq(pools,case[2],"whirlpool tiles in "..case[3])
  check(#entries>=6,"ways into them: "..#entries)
  local bad
  for _,e in ipairs(entries) do
    local game=open(map,e[1],e[2],e[3])
    press(game,"z");finish(game,"z")
    local p=game.player
    local x,z=e[1]+4*e[4][1],e[2]+4*e[4][2]
    if p.x~=x or p.z~=z or p.map~=map or p.travel~="surf" or game.world.effect then
      bad=("%d,%d %s ends at %s,%s"):format(e[1],e[2],e[3],p.x,p.z)
    end
  end
  eq(bad,nil,"each is three tiles across in "..case[3])
end

T.finish()
