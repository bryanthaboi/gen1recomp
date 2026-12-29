-- luajit tests/gen4/wipes_test.lua
-- The ways into a battle on the water and against legendary Pokémon: who gets
-- which, and what stands where at which update.
local T=require("tests.harness").suite("HeartGold wipes")
local Wipes=require("src.core.game4.battle.Wipes")
local base=require("src.core.game4.maps.Cameras")[0]
local function near(a,b,name) T.check(math.abs(a-b)<1e-6,name..": "..a) end

for species,kind in pairs({[150]="legend",[249]="lugia",[250]="hooh",[380]="legend",[381]="legend",
    [382]="legend",[383]="legend",[384]="legend"}) do
  T.eq(Wipes.kind(species,0),kind,"species "..species)
  T.eq(Wipes.kind(species,7),kind,"also on the water, species "..species)
end
for _,species in ipairs({16,144,151,243,244,245,251,385}) do T.eq(Wipes.kind(species,2),nil,"none for "..species) end
T.eq(Wipes.kind(72,7),"wave","waves on the water")

-- Two flashes, then the field sways under two pictures of waves.
local function lights(kind,from,to)
  local t={}
  for tick=from,to do t[#t+1]=Wipes.brightness(kind,tick) end
  return t
end
T.same(lights("wave",3,24),{0,0,5,10,16,16,16,11,6,0,0,0,5,10,16,16,16,11,6,0,0,0},"two flashes")
T.eq(Wipes.sway(25,40),0,"still")
local far=0
for y=0,191 do far=math.max(far,math.abs(Wipes.sway(26,y))) end
T.eq(far,3,"three pixels each way")
for y=0,180 do T.eq(Wipes.sway(27,y),Wipes.sway(26,y+4),"it goes up four lines an update") end
T.eq(Wipes.waves(25),nil,"no waves yet")
T.same({Wipes.waves(26)},{0,0},"the first starts at once")
T.same({Wipes.waves(32)},{math.floor(8*6+80*36/900),16},"swinging sixteen pixels")
T.eq(select(3,Wipes.waves(36)),nil,"the second waits")
T.eq(select(3,Wipes.waves(37)),0,"eleven updates")
T.eq(select(3,Wipes.waves(46)),80,"and speeds up")
T.eq(select(3,Wipes.waves(55)),320,"until it covers everything")
T.eq((Wipes.waves(56)),320,"after the first")
T.eq(Wipes.over("wave"),57,"then the screen is black")

-- Sixteen cameras, each later than the ticks before it.
T.same(lights("legend",4,15),{0,0,5,10,16,16,16,11,6,0,0,0},"one flash")
local cuts,last={},nil
for tick=16,80 do
  local c=Wipes.camera("legend",tick,base)
  local id=c.angle.."/"..(c.yaw or "")
  if id~=last then cuts[#cuts+1]=tick; last=id end
end
T.same(cuts,{16,21,26,31,35,39,43,47,51,55,59,62,65,67,69,71,73},"the camera jumps")
local c=Wipes.camera("legend",31,base)
T.same({c.angle,c.yaw,c.fov},{0xE602,0x1000,0x691},"the third one")
near(1/c.inv,666.922119,"always as far away")
T.eq(Wipes.brightness("legend",74),0,"the end starts white")
T.eq(Wipes.brightness("legend",79),8,"half way")
T.eq(Wipes.over("legend"),86,"and is over")

-- Ho-Oh and Lugia: the view widens, and then the camera flies in.
for kind,left in pairs({hooh=6.922119,lugia=116.922119}) do
  T.eq(Wipes.camera(kind,17,base).fov,0x5C1,kind.." starts as it is")
  T.eq(Wipes.camera(kind,37,base).fov,0x641,kind.." widens")
  T.eq(Wipes.camera(kind,57,base).fov,0x6C1,kind.." all the way")
  near(1/Wipes.camera(kind,64,base).inv,666.922119,kind.." waits")
  near(1/Wipes.camera(kind,72,base).inv,left,kind.." flies in")
  near(1/Wipes.camera(kind,100,base).inv,left,kind.." stays")
  T.eq(Wipes.camera(kind,72,base).angle,base.angle,kind.." never turns")
  T.eq(Wipes.over(kind),135,kind.." ends in white")
end
T.eq(base.fov,0x5C1,"the map keeps its camera")

-- Without a screen the time still passes.
local game={battle={foe={species=381},terrain=0}}
local wipe=Wipes.new(game)
local n=0
repeat n=n+1 until wipe:update(1/30)
T.eq(n,89,"three updates after it is white")
T.eq(Wipes.new({battle={foe={species=16},terrain=2}}),nil,"a Pidgey has the ordinary one")

-- A battle takes the one it needs, and starts when that is over.
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local r=Run.new(cart,require("tests.gen4.support.route33_save")(0,155))
for species,kind in pairs({[381]="legend",[16]="none"}) do
  r.game:startBattle(species,20,function() end)
  local b=r.game.battle
  T.eq(b.transition.kind or "none",kind,"battle with "..species)
  for _=1,120 do if b.transition then b:update(1/30) end end
  T.check(not b.transition and b.phase~="transition","the battle begins")
  r.game.battle=nil
end
T.finish()
