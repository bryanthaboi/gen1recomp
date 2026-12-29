-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/field_sound_test.lua
local T=require("tests.harness").suite("HeartGold field sound")
local Maps=require("src.core.game4.Maps")
Maps[467]=Maps.all[467] -- the Power Plant, also while its region is shut
local Game=require("src.core.Game4")
local World=require("src.core.game4.World")
local Sound=require("src.core.game4.field.Sound")
local Commands=require("src.core.game4.field.Commands")
local Movement=require("src.core.game4.field.Movement")
local Party=require("src.core.game4.Party")
local Dex=require("src.core.game4.Dex")
local Gear=require("src.core.game4.Gear")
local Mart=require("src.core.game4.Mart")
local Menu=require("src.core.game4.FieldMenu")
local function noop() end
local log,ambient={},{}
local g=Game.new()
g.player={map=60,x=0,z=1,dir="right"}
g.audio={
  effect=function(self,id,pitch)
    if self.muted then return false end
    log[#log+1]=pitch and {id,pitch} or id
    self.active=id
    return true
  end,
  effectPlaying=function(self,id) return id==self.active end,
  stopEffect=function(self,id) if self.active==id then self.active=nil end end,
  cry=function(self,id,pattern)
    log[#log+1]={"cry",id,pattern}
    self.crying=true
  end,
  cryPlaying=function(self) return self.crying end,
  fanfare=function(_,id) log[#log+1]=id end,
  ambient=function(_,...) ambient={...} end,
  play=function(_,id) log[#log+1]=id end,
}
local function expect(expected,label)
  T.same(log,expected,label)
  log={}
end

-- A turn in place must not repeat a bump at the display frame rate.
g.world={step=noop}
g:walk("right")
g.time=0.1
g:walk("right")
g.time=17/Movement.rate
g:walk("right")
expect({"bump","bump"},"wall movement cooldown")
local tiles={[0]=0,0x600,0,0,2,0,0xd00}
g.world.tile=function(_,map,x) return tiles[x] end
g.motion={duration=8/Movement.rate}
for i=1,6 do
  Sound.step(g,{map=60,x=i,z=1},i==3)
  g.time=g.time+g.motion.duration
  g.player.x=i
end
expect({2160,2157,2167,2167,2164},"wood, alternating steps, run, grass edges and bridge")
g.motion=nil
g.choice=1
g:action("z")
g:action("left")
expect({{"cry",152},{1543,2^(-512/768)}},"rotation precedes new cry")
g.time=g.time+11/60
Sound.update(g)
g:action("z")
expect({{"cry",155}},"rotation ends, no repeat while zooming")
g.choice,g.inspectChoice,g.confirmChoice=nil,nil,nil
g.battle={keypressed=noop}
g:action("z")
expect({},"field input does not double battle effects")
g.battle=nil
local menu=setmetatable({icons={[2]=true,[3]=true},cursor=2,time=0},Menu)
g.menu=menu
g:action("down")
g:action("x")
expect({"confirm",2368},"field menu cursor and cancel")

-- The native script waits for a particular SE, or the current cry.
local s={p=g.player,game=g,get=function(_,x) return x end,flush=noop}
local function run(op,x,y) Commands.run(s,op,40,x,y) end
local sound=coroutine.wrap(function()
  run(73,1538)
  run(75,1539)
  run(75,1538)
  run(76,183,0)
  run(77)
  return "finished"
end)
T.eq(sound(),"wait","active field effect blocks")
expect({1538},"wait ignored unrelated door")
run(74,1538)
T.eq(sound(),"wait","cry blocks separately")
expect({{"cry",183,0}},"scripted Marill cry")
g.audio.crying=false
T.eq(sound(),"finished","wait ends with cry")
local machine=coroutine.wrap(function() run(487,2) end)
g.world=g.world or {}
local kind,heal=machine()
T.eq(kind,"task","healing machine places a ball")
expect({1533},"the first ball at once")
heal:update(14/Movement.rate)
expect({1533},"then the second")
heal:update(14/Movement.rate)
expect({1183},"then the healing music")
g.audio.muted=true
T.check(heal:update(73/Movement.rate),"muted effects never block the script")
machine()
g.audio.muted=false
run(73,2133)
T.same(ambient,{2133,127,128},"Guide Gent starts the coast loop")
run(74,2133)
T.check(ambient[1]==nil,"Guide Gent stops the loop")

local path=os.getenv("HEARTGOLD_ROM")
if path and path~="" then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  local p=g.player
  g.cart,g.world=cart,World.new(cart)
  local function at(map,x,z,expected,label)
    p.map,p.x,p.z=map,x,z
    Sound.ambient(g)
    T.same(ambient,expected,label)
  end
  at(60,680,404,{2134,46,96},"New Bark windmill outer edge")
  at(60,681,405,{2134,96,64},"overlapping windmill plate uses last match")
  at(60,685,404,{},"leaving range restores music")
  at(67,538,404,{2133,96,64},"Cherrygrove shore")
  at(73,491,233,{2132,64,96},"Violet stream")
  at(110,13,16,{2135,127,32},"Sprout Tower central pillar")
  at(155,15,20,{2135,96,64},"Sprout Tower second floor")
  at(156,15,20,{2135,64,96},"Sprout Tower top floor")
  at(135,15,15,{},"no lingering tower ambience in the gym")
  at(467,13,7,{2136,96,64},"the engine of the Power Plant")
  at(96,42,36,{2146,64,96},"the fountain of the National Park")
  at(96,44,36,{2146,127,32},"beside it")
  at(487,43,36,{2146,96,64},"also during the Bug-Catching Contest")
  at(282,10,11,{2147,96,64},"the crowd above the Pokéathlon Dome")

  p.map,p.x,p.z,p.party=60,695,397,{}
  g.place=noop
  g:walk("up")
  g:updateMotion(3)
  g:walk("down")
  g:updateMotion(3)
  expect({1540,1538,1540,1542},"house opens then closes behind player on exit")
  p.map,p.x,p.z=73,479,258
  g:walk("up")
  g:updateMotion(3)
  expect({1543},"automatic gym door")
  g.place=nil

  p.sprite,p.starter,p.money=0,155,3000
  p.contacts,p.mapCard={["0"]=true,["1"]=true},true
  p.party={{species=155,level=5},{species=16,level=5}}
  require("src.core.game4.battle.Roster").prepare(cart,p)
  local party=Party.new(cart,p,noop)
  party.audio=g.audio
  party:mousepressed(360,64,1)
  party:keypressed("z")
  local function pass(n) for _=1,n do party:update(1/60) end end
  pass(100)
  party:keypressed("x")
  pass(60)
  expect({1500,1500,{"cry",16},2368},"party summary cries for selected member once")
  local dex=Dex.new(cart,p,noop)
  dex.audio=g.audio
  local function frames(n) for _=1,n do dex:update(1/60) end end
  frames(120)
  log={}
  dex:keypressed("z")
  frames(100)
  for _,key in ipairs({"right","left","z","right","x","x"}) do
    dex:keypressed(key)
    frames(100)
  end
  expect({2290,2280,2280,2281,2280,2180,2284,2368,2368},"Dex cursor, Area page, the scales of the Size page and the way back")
  local gear=Gear.new(cart,p,noop)
  gear.audio=g.audio
  require("src.core.Input"):init(true)
  for _,key in ipairs({"z","down","z","z","x","x","left","z"}) do gear:keypressed(key) end
  for _=1,30 do gear:update(1/60) end
  for _,key in ipairs({"x","x"}) do gear:keypressed(key) end
  expect({2370,2367,2369,2369,2168,2170,2368,2367,2370,2368,2368},"phone and map card")
  local mart=Mart.new(cart,p,noop,"normal")
  mart.audio=g.audio
  for _,key in ipairs({"z","z","up","z","z"}) do mart:keypressed(key) end
  expect({1500,1500,1591,1500,1603},"shop register after successful purchase")

  -- Follow the handoff far enough to catch an accidental second entry cry.
  local function arrivals(expectedCries,label)
    local cries={}
    for i=1,1800 do
      g.battle:update(1/60)
      if g.battle.phase=="choose" then break end
    end
    T.eq(g.battle.phase,"choose",label.." reaches the command prompt")
    for _,cue in ipairs(log) do
      if type(cue)=="table" and cue[1]=="cry" then cries[#cries+1]=cue[2] end
    end
    T.same(cries,expectedCries,label)
    log={}
  end
  g.player=require("src.core.game4.Profile").new(0,"Tester")
  g.player.starter=155
  require("src.core.game4.battle.Roster").prepare(cart,g.player)
  g:startBattle(16,3)
  T.same(log,{"wild"},"field starts music before the wild transition")
  arrivals({16,155},"wild encounter entrance cries once per side")
  g:challenge("trainer",20,noop)
  T.eq(log[1],1118,"Falkner gym music (SEQ_GS_VS_GYMREADER=1118) precedes the battle intro")
  arrivals({16,155},"Falkner entrance cries once per side")
  g:challenge("trainer",21,noop)
  T.eq(log[1],1118,"Bugsy gym music (SEQ_GS_VS_GYMREADER=1118) precedes the battle intro")
  arrivals({123,155},"Bugsy entrance cries once per side")
  g:challenge("trainer",486,noop)
  T.eq(log[1],1120,"Proton Rocket music (SEQ_GS_VS_ROCKET=1120) precedes the battle intro")
  arrivals({41,155},"Proton entrance cries once per side")
  g:challenge("trainer",1,noop)
  T.eq(log[1],1119,"Silver rival music (SEQ_GS_VS_RIVAL=1119) precedes the battle intro")
  arrivals({92,155},"Silver entrance cries once per side")
end
T.finish()
