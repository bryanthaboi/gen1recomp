-- People, signs and warps of a mod on a real Black map.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod maps skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Support=require("tests.support.ds_maps")
Support.roundtrip(T,cart,5)
T.eq(cart.edits,nil,"reading changes nothing")
local values={PLACE="LANDMARK_NUVEMA_TOWN",name="Nuvema Town",MAP="ZONE_319",OTHER="ZONE_6",NEWX=763,PX=755,QX=756,PY=650,SX=757,SY=650,SPRITE=5,first=0,other=6,map=319}
local game=require("src.core.Game5").new()
local Text=require("src.core.game5.Text").new(cart)
for index=0,20 do if Text:get(89,index)==values.name then values.place=index end end
Support.write("black",values)
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then require("src.mods.DSHost").start(game,"black") end
local p=game.player
p.stage,p.starter,p.name,p.season,p.townMap,p.gender=5,495,"Test",1,true,"boy"
p.party[1]=game.battle:mon(497,50,20)
game:scene("field")
game:place({map="zone:319",x=754,y=652,dir="up"})
require("src.core.game5.Lifecycle").enter(game,true)
local zone=game.field:zone(p.map)
Support.check(T,game,{
  person=function(id) for _,o in ipairs(game.field:actors(p)) do if o.id==id then return o end end end,
  warp=function(index) local w=zone.warps[index-1] return {w.zone,w.anchor} end,
  counts=function() return {#zone.list,zone.warpCount} end,
  place=function() return require("src.core.game5.Text").new(cart):get(89,values.place) end,
  weather=function() return zone.weather end,
  free=function() for _=1,30 do game:step(1/60) end return game.mode=="field" and not game.script end,
  talk=function(x,y)
    p.x,p.y,p.dir=x,y+1,"up"
    game:interact()
  end},values)
T.finish("Black mod maps")
