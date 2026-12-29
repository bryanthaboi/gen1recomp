-- People, signs and warps of a mod on a real HeartGold map.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold mod maps skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"),version)
f:close()
local Support=require("tests.support.ds_maps")
Support.roundtrip(T,cart,4)
T.eq(cart.edits,nil,"reading changes nothing")
local values={PLACE="LANDMARK_GOLDENROD_CITY",name="Goldenrod City",place=require("src.core.game4.Maps").all[76].section,MAP="GOLDENROD_POKECENTER_1F",OTHER="GOLDENROD",NEWX=9,PX=8,QX=6,PY=14,SX=10,SY=13,SPRITE=5,first=0,other=76,map=185}
Support.write(version,values)
local p=require("tests.gen4.support.goldenrod_save")(0,155)
p.map,p.x,p.z,p.dir=185,7,16,"up"
local game=require("tests.gen4.support.field_run").new(cart,p).game
game.scene.height=function(_,...) return game.world:height(...) end
game.adopted,game.events=nil,nil
require("src.mods.DSHost").start(game,version)
game:place()
game.fade=nil
for _=1,60 do game.events:update(1/30) end
Support.check(T,game,{
  person=function(id) for _,o in ipairs(game.world:objects(185)) do if o.id==id then return o end end end,
  warp=function(index) local w=game.world:warps(185)[index] return {w.map,w.anchor} end,
  counts=function() return {#game.world:allObjects(185),#game.world:warps(185)} end,
  place=function() return require("src.core.game4.Hud").placeName({cart=cart},76) end,
  weather=function() return game.world:weather(185) end,
  free=function() return game:roaming() end,
  talk=function(x,z)
    p.x,p.z,p.y,p.dir=x,z+1,nil,"up"
    game.events:talk()
  end},values)
local Weather,cameras=require("src.core.game4.field.Weather"),require("src.core.game4.maps.Cameras")
for number,camera in pairs(cameras) do
  local top,middle=Weather.haze(camera,0),Weather.haze(camera,96)
  T.check(top>=(camera.ortho and 0.1 or 0) and top<0.95 and middle<=top,("camera %d can show weather: %.3f %.3f"):format(number,top,middle))
end
T.finish("HeartGold mod maps")
