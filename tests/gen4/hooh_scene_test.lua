-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/hooh_scene_test.lua
-- The Kimono Girls' dance on the Bell Tower, Ho-Oh and its film, the monks who
-- look at the wings and Lugia, with the real maps, scripts and messages.
local T=require("tests.harness").suite("HeartGold Ho-Oh scene")
local Bell=require("src.core.game4.field.Legend.Bell")
local Camera=require("src.core.game4.field.Legend.Camera")
local Film=require("src.core.game4.field.Legend.Film")
local check,eq,same=T.check,T.eq,T.same

-- The bell by the tick (Field3dObjectTaskUpdate_ClearBellCutscene).
do
  local bell=Bell.new(1,2,3)
  same(bell:models(),{},"no bell before it rises")
  bell:rise()
  same({bell:left(),#bell:models()},{62,0},"it needs 62 ticks")
  bell:tick()
  same({bell:models()[1].tick,bell:models()[1].clips[1]},{0,19},"the first picture")
  for _=1,60 do bell:tick() end
  same({bell:models()[1].tick,bell:left()},{60,1},"the last picture")
  bell:tick()
  same({bell:models()[1].tick,bell:models()[1].clips[1],bell:left()},{0,22,0},"then it hangs there")
  for _=1,61 do bell:tick() end
  eq(bell:models()[1].tick,0,"and swings round and round")
  bell:tick()
  bell:ring(true)
  bell:tick()
  same({#bell:models(),bell:models()[1].model,bell:models()[1].tick},{1,25,0},"it rings alone")
  for _=1,30 do bell:tick() end
  same({bell:models()[1].model,bell:models()[1].tick,bell:left()},{25,30,1},"for 31 ticks")
  bell:tick()
  same({bell:models()[1].model,bell:models()[1].tick},{18,32},"while it swung on")
  bell:ring(false)
  bell:tick()
  local all=bell:models()
  eq(#all,5,"the bells of the corners ring too")
  same({all[2].model,all[2].x,all[2].y,all[2].z},{32,201,-71,147},"in their places")
  bell:ring()
  bell:tick()
  eq(#bell:models(),5,"as they did before")
end

-- The camera jumps from where the map's looks and glides from the player.
do
  local preset={angle=0xF242,inv=1/666.922119,near=150,fov=0x5C1,y=30.61,z=-30.05,far=1700}
  local camera=Camera.new(preset)
  same({camera.view.angle,camera.view.y,camera.view.x},{0xF242,30.61,0},"it begins with the map's")
  camera:glide(0)
  eq(camera:left(),200,"a long glide")
  camera:move(1)
  camera.path=nil
  check(math.abs(camera.view.y-(30.61-148.605))<1e-6 and camera.view.x==198,"a jump counts from the map's camera")
  camera:glide(1)
  camera:glide(0)
  eq(camera:left(),20,"one glide at a time")
  for _=1,10 do camera:tick() end
  check(math.abs(camera.view.x-99)<1e-6 and camera.view.near==150,"half of the way")
  camera:tick(camera:left())
  check(camera.view.fov==0xCC1 and math.abs(camera.view.y-495.6323)<1e-6 and camera:left()==0,"the end")
end

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="belltower" or Maps.region[id]=="whirl" then Maps[id]=row end
end
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local ROOF,LOWER,FALLS,BASIN=340,111,243,244
local HOOH,LUGIA=250,249

local order,sounds,tick
local function start(sprite,map,x,z,dir)
  local p=goldenrod(sprite,155)
  for badge=2,7 do Profile.giveBadge(p,badge) end
  -- The five sisters are beaten and wait on the roof.
  p.vars[tostring(0x410C)],p.vars[tostring(0x40FA)]=6,1
  for id,on in pairs({[0x103]=true,[0x93]=true,[578]=true,[579]=true,[580]=false,[581]=true,[572]=true}) do
    p.flags[tostring(id)]=on
  end
  p.map,p.x,p.z,p.dir=map,x,z,dir
  order,sounds,tick={},{},0
  local r=Run.new(cart,p,{onMessage=function(_,bank,id) order[#order+1]=bank.."/"..id end})
  function r.game.effect(_,id) sounds[#sounds+1]={id,tick} end
  local update=r.ev.update
  function r.ev.update(...) tick=tick+1;return update(...) end
  r.dt=1/30
  return r
end
local function count(id) local n=0;for _,s in ipairs(sounds) do if s[1]==id then n=n+1 end end return n end
local function said() return table.concat(order," ") end
-- How the battle ends is up to the test.
local function battle(r,how)
  local met={}
  function r.game.startBattle(_,species,level,after,_,_,what)
    met[#met+1]={species,level,what and what.scripted}
    after(how)
  end
  return met
end

-- The whole scene. Nothing but the messages wants a button.
local function dance(sprite)
  local r=start(sprite,ROOF,15,21,"up")
  check(not r:shown(5) and r:shown(0) and r:shown(4),"the dancers wait, but no bird")
  local pressed=0
  local film
  local action=Film.action
  function Film.action(self) pressed=pressed+1;film=self;return action(self) end
  r:press("up")
  Film.action=action
  check(pressed>0 and film.index==2,"no button ends the film")
  eq(said(),"58/0 58/2 58/3","the messages")
  same({r:flag(0x10A),r:var(0x40FA),r:flag(578)},{true,2,false},"the scene is over")
  check(r:shown(5) and r.game.pc==nil and not r.w.legend and not r.w.effect,"Ho-Oh is there and nothing is left over")
  same({count(2312),count(2316),count(2327),count(2314),count(2349)},{1,6,6,5,4},"the sounds")
  check(r.sounds[1163] and r.sounds[1165],"the music of the dance and of Ho-Oh")
  check(tick>2200 and tick<2500,"it takes "..tick.." ticks")
  eq(r:var(0x400B),0,"the wind may blow again")
  return r
end

for _,case in ipairs({{"won",0},{"caught",97},{"fled",0}}) do
  local how=case[1]
  local r=dance(case[2])
  local met=battle(r,how)
  order={}
  r:walk(ROOF,15,17,"up")
  eq(said(),"58/4",how..": Ho-Oh cries")
  same(met,{{HOOH,45,true}},how..": a battle")
  same({r:flag(0x108),r:var(0x4081),r:shown(5),r:flag(580),r:flag(572),r:flag(0x241)},
    {true,3,false,true,false,false},how..": the story goes on")
  eq(r:flag(0x116),how=="caught",how..": the flag of a Ho-Oh in a Ball")
  check(r:continue(),how..": Continue")
  r:load(r.p)
  check(not r:shown(5) and not r:shown(0),how..": nobody is there next time")
end

-- A lost battle brings the player to the Center. Ho-Oh waits on the roof.
do
  local r=dance(0)
  local met=battle(r,"lost")
  r:walk(ROOF,15,17,"up")
  same({r.blackouts,#met,r:flag(0x108),r:var(0x4081)==3},{1,1,false,false},"lost: a blackout")
  check(r:continue(),"lost: Continue")
  r:go(ROOF,15,21,"up")
  check(r:shown(5) and r:shown(0),"lost: Ho-Oh and the sisters are still there")
  sounds={}
  r:press("up")
  eq(count(2312),0,"lost: no second dance")
  battle(r,"caught")
  r:walk(ROOF,15,17,"up")
  same({r:flag(0x108),r:var(0x4081),r:shown(5)},{true,3,false},"lost: another try")
end

-- The monk on the first floor looks at the Rainbow Wing.
local Wing=require("src.core.game4.field.Legend.Wing")
do
  local show,kind=Wing.show
  function Wing.show(game,k) kind=k;return show(game,k) end
  local r=start(0,LOWER,8,11,"up")
  local trigger
  for _,t in ipairs(r.ev.data.tiles) do if t.var==0x40F3 then trigger=t end end
  check(trigger,"the monk bars the way")
  r:go(LOWER,trigger.x,trigger.z+1)
  r:press("up")
  same({kind,r:var(0x40F3),count(2319)},{0,1,1},"he sees the Rainbow Wing")
  check(said():match("^57/2") and not r.w.legend,"what he says: "..said())
  check(r:continue(),"and is saved")
  -- And his brother in the Whirl Islands at the Silver Wing.
  r=start(97,FALLS,36,31,"up")
  r:talk("up")
  eq(said(),"124/1","no Silver Wing, no way")
  r.p.flags[tostring(0x94)]=true
  order,kind={},nil
  r:talk("up")
  same({kind,r:flag(0x106),said()},{1,true,"124/2 124/3"},"he sees the Silver Wing")
  order={}
  r:load(r.p)
  check(r.w:object(FALLS,0).x==34,"and stands aside from then on")
  r:go(FALLS,34,30,"up")
  eq(said(),"124/4","he lets the player pass")
  Wing.show=show
end

-- Lugia waits at the bottom of the Whirl Islands, 25 levels higher.
for _,how in ipairs({"caught","won","fled","lost"}) do
  local r=start(0,BASIN,16,20,"up")
  r.p.flags["579"]=false
  r:load(r.p)
  r.p.travel="surf"
  check(r:shown(5),how..": Lugia")
  local met=battle(r,how)
  order={}
  check(r:press("up") and r:press("up"),how..": over the water to it")
  r:talk("up")
  same({order[1],met[1] and met[1][1],met[1] and met[1][2]},{"125/4",LUGIA,70},how..": a battle with Lugia")
  same({r:flag(0x109),r:flag(0x117),r:flag(579),r.blackouts},
    {how~="lost",how=="caught",how~="lost",how=="lost" and 1 or 0},how..": afterwards")
end

-- The wind blows on the roof until the bell rises, and again at the end.
do
  local r=start(0,ROOF,15,22,"up")
  local wind={}
  function r.game.audio.ambient(_,id,level,music) wind[#wind+1]=tostring(id).." "..tostring(level).." "..tostring(music) end
  function r.game.audio.stopEffect(_,id) if id==2153 then wind[#wind+1]="stop" end end
  r:press("up")
  same(wind,{"2153 96 64"},"the wind")
  r:press("up")
  same({wind[2],wind[3],wind[4],wind[5]},{"2153 96 64","stop","stop","2153 96 64"},"stops for the dance and the film")
  eq(wind[#wind],"2153 96 64","and blows at the end")
end

-- The film by the tick, as legendary_cinematic.c counts.
do
  local r=start(0,ROOF,15,21,"up")
  local game,resumed=r.game,0
  local resume=game.events.resume
  function game.events.resume(...) resumed=resumed+1;return resume(...) end
  check(not Film.start(game,1) and not game.pc,"HeartGold has no film of Lugia")
  sounds={}
  Film.start(game,0)
  local film,parts=game.pc,{}
  for n=1,400 do
    tick=n
    film:update(1/30)
    parts[film.index]=(parts[film.index] or 0)+1
    if not game.pc then break end
  end
  same(sounds,{{2352,9},{2350,49},{2354,87},{2351,107},{2349,144},{2349,208},{2349,272},{2349,336}},"the sounds of the film")
  same({parts[1],tick,resumed},{135,346,1},"its length, and the field comes back")
end

T.finish()
