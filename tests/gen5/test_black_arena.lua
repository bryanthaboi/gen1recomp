-- Battlefields by zone, ground, season and weather.
local path=os.getenv("BLACK_ROM")
if not path then print("Black battlefields skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black battlefields")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Arena=require("src.core.game5.battle.Arena")
local Lighting=require("src.core.game5.battle.Lighting")
local g=require("src.core.Game5").new()
g:init(cart,{storage={read=function() end,save=function() return true end}})
g:place({map="bedroom",x=5,y=6,dir="up"})

local function ids(background,terrain,season)
  local e=Arena.ids(cart,{background=background,terrain=terrain},season)
  return {e.field,e.joints,e.stage,e.lit}
end
T.same(ids(0,5,1),{34,35,32,true},"Route 1")
T.same(ids(1,1,3),{38,42,3,true},"autumn field and ground")
T.same(ids(0,10,4),{34,35,7,true},"water ignores the season")
T.same(ids(4,0,1),{54,55,8,false},"cave without sunlight")
T.same({ids(15,0,1)[1],ids(15,16,1)[1]},{78,80},"N and Ghetsis")
T.same(ids(9,4,1),{64,65,6,false},"indoors")
T.same(ids(16,0,1),{82,83,27,false},"castle")

T.eq(Arena.terrain(61),6,"water")
T.eq(Arena.terrain(4),5,"grass")
T.eq(Arena.terrain(999),0,"unlisted ground")

local rows=cart:member(Arena.archive,0)
for background=0,17 do
  for terrain=0,16 do
    if rows:byte(background*36+3+terrain)~=255 then
      for season=1,4 do
        local field,joints,stage=Lighting.models(cart,{background=background,terrain=terrain},season)
        T.check(field and joints.frames>0 and stage:skin()[1],"battlefield "..background.." "..terrain)
      end
    end
  end
end
local wood=Lighting.models(cart,{background=3,terrain=0},1)
T.eq(Lighting.ground(wood:skin()),2,"the sky comes first in some models")

local function place(id,x,y,kind) local map=g.field:mapName(id) g.player.map,g.player.x,g.player.y,g.player.rail=map,x,y,nil return Arena.at(g,kind) end
T.eq(place(317,20,20).background,0,"Route 1's zone")
T.eq(place(26,5,5).background,9,"a house")
T.eq(place(155,20,20).background,6,"zone 155")
local lesson=place(26,5,5,"tutorial")
T.same({lesson.background,lesson.terrain},{0,5},"the catching lesson is always on Route 1")
T.same({Arena.classTerrain(lesson,82).terrain,Arena.classTerrain(lesson,81).terrain},{16,5},"Ghetsis's ground")

local night={hour=1,min=0}
local here={light=32}
local function shade(weather) return table.concat(Arena.color(cart,here,1,night,weather)," ") end
T.neq(shade(),shade("hail"),"a blizzard changes the light")
T.finish()
