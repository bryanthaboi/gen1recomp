-- Weather in the field: a/0/5/6, a/0/6/2 and overlays 24 to 28.
local path=os.getenv("BLACK_ROM")
if not path then print("Black weather skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local View=require("src.core.game5.field.WeatherView")
local Kinds=require("src.core.game5.field.WeatherKinds")
local Animation=require("src.import.gen5.Animation")
local Nitro=require("src.core.game4.Nitro")

local function game(id,instant)
  local g={time=2,mode="field",background="field",season=1,sounds={},hums={},
    player={map="zone:6",x=20,y=20},weather={map="zone:6",id=id,instant=instant}}
  g.field={cart=cart,zone=function() return {id=6,area=2,weather=0} end}
  g.audio={ambient=function(_,hum) g.hums[#g.hums+1]=hum or 0 end,
    effect=function(_,sound) g.sounds[sound]=(g.sounds[sound] or 0)+1 end}
  return g
end
local function ticks(g,n,each)
  for _=1,n do
    View.update(g,1/30)
    if each then each(g.field.weather) end
  end
end

for id,kind in pairs(Kinds) do
  if kind.sprites then
    local bank=assert(Animation.nanr(cart:member(View.archive,kind.sprites[4])))
    local count=#bank.animations>1 and #bank.animations or #bank.animations[1].frames
    local g=game(id,true)
    local most,frames,fine=0,0,true
    ticks(g,900,function(w)
      most=math.max(most,#w.list)
      for _,s in ipairs(w.list) do
        frames=math.max(frames,s.frame+1)
        if s.frame%1~=0 or s.x~=s.x then fine=false end
      end
    end)
    T.check(most>0 and most<=32,"weather "..id.." keeps to 32 sprites")
    T.check(fine and frames<=count,"weather "..id.." uses its own frames")
  end
  for i,member in ipairs(kind.layers or {}) do
    local set=Nitro.textures(cart:member(View.archive,member))
    T.check(set.textureByIndex[0].width>=32,"weather "..id.." layer "..i)
  end
  -- It fades in, stays, and is gone some time after the sky clears.
  local g=game(0)
  ticks(g,1)
  T.eq(g.field.weather,nil,"clear sky before weather "..id)
  g.weather={map="zone:6",id=id,instant=false}
  ticks(g,1)
  T.eq(g.field.weather.phase,"in","weather "..id.." starts to fade in")
  T.check(View.shader(g.field,"zone:6").offset>=kind.fog[2]-3,"weather "..id.." starts without fog")
  local n=0
  while g.field.weather.phase=="in" and n<600 do ticks(g,1) n=n+1 end
  T.eq(g.field.weather.phase,"main","weather "..id.." settles")
  T.check(n>=kind.fog[4]-1,"weather "..id.." waits for its fog")
  if id~=7 then T.eq(View.shader(g.field,"zone:6").offset,kind.fog[3],"weather "..id.." fog") end
  T.eq(g.hums[1],kind.sound,"weather "..id.." sound")
  g.weather=nil
  n=0
  while g.field.weather and n<2000 do ticks(g,1) n=n+1 end
  T.check(not g.field.weather and n>=kind.fog[5],"weather "..id.." leaves")
  T.eq(View.shader(g.field,"zone:6"),nil,"clear sky after weather "..id)
  if kind.sound then T.eq(g.hums[#g.hums],0,"weather "..id.." falls silent") end
end

-- An instant change is complete at once.
local g=game(1,true)
ticks(g,1)
T.eq(g.field.weather.phase,"main","instant snow")
T.check(#g.field.weather.list>=15,"snow already falls")
local shader=View.shader(g.field,"zone:6")
T.eq(shader.offset,0x7f5f,"instant fog")
T.eq(shader.step,4,"fog slope of snow")
T.eq(View.shader(g.field,"zone:7"),nil,"no fog on another map")

-- Walking over a border fades. A door does not.
local function cross(seamless)
  local s=game(2,true)
  ticks(s,1)
  s.player.map,s.crossed="zone:7",seamless
  s.weather=nil
  ticks(s,1)
  return s
end
T.eq(cross(true).field.weather.phase,"out","rain fades over a border")
local inside=cross(false)
T.eq(inside.field.weather,nil,"no rain behind a door")
T.eq(inside.hums[#inside.hums],0,"and no sound")

-- Lightning, gusts and their sounds.
local thunder=game(6,true)
local dark,bright=99,0
ticks(thunder,3000,function(w) dark,bright=math.min(dark,w.glow[1].color[1]),math.max(bright,w.glow[1].color[1]) end)
T.check((thunder.sounds[0x692] or 0)>2 and thunder.sounds[0x693],"near and distant thunder")
T.check(bright>=24 and dark<=9,"flashes light the map")
T.eq(thunder.hums[1],0x690,"heavy rain")
local storm=game(7,true)
local parts={}
ticks(storm,2000,function(w) parts[w.part]=true; if w.part==2 then parts.both=w.layers[2].on end end)
T.check(parts[1] and parts[2] and parts[3] and parts[4],"wind comes and goes")
T.check(parts.both,"second layer in the wind")
T.check(storm.sounds[0x71f],"a gust announces the wind")

-- Battles silence the field, and the sprites follow the camera.
storm.mode="battle"
ticks(storm,1)
T.eq(storm.hums[#storm.hums],0,"silent in battle")
storm.mode="field"
ticks(storm,1)
T.check(storm.hums[#storm.hums]~=0,"heard again after battle")
local walk=game(3,true)
ticks(walk,1)
local w=walk.field.weather
w.list={{x=100,y=100,vx=0,vy=0,push=0,age=0,life=99,frame=0}}
walk.player.x=21
ticks(walk,1)
T.eq(w.list[1].x,84,"sprites stay behind when the player walks")

-- a/0/6/2 record values.
local list=require("src.core.game5.field.Light").table(cart,View.lights,9)
local light=list[require("src.core.game5.field.Light").pick(list,1,12*60)]
T.eq(table.concat(light.fog,","),"26,20,5","sandstorm fog color")
T.finish("Black weather")
