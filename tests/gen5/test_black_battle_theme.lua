-- The song, victory song and opening of each battle.
local path=os.getenv("BLACK_ROM")
if not path then print("Black battle themes skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black battle themes")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Theme=require("src.core.game5.battle.Theme")
local g=require("src.core.Game5").new()
g:init(cart,{storage={read=function() end,save=function() return true end}})
g:place({map="bedroom",x=5,y=6,dir="up"})

local function row(t) return {t.song,t.win,t.opening} end
T.same(row(Theme.trainer(37)),{1133,1149,10},"Cheren")
T.same(row(Theme.trainer(38)),{1133,1149,11},"Bianca")
T.same(row(Theme.trainer(11)),{1132,1150,14},"a Gym Leader")
T.same(row(Theme.trainer(78)),{1135,1150,23},"the Elite Four")
T.same(row(Theme.trainer(89)),{1136,1152,27},"Alder")
T.same(row(Theme.trainer(101)),{1138,1151,29},"N at the castle")
T.same(row(Theme.trainer(82)),{1139,1151,30},"Ghetsis")
T.same(row(Theme.trainer(39)),{1134,1169,5},"Team Plasma")
T.same(row(Theme.trainer(2)),{1130,1149,5},"a Youngster outdoors")
T.eq(Theme.trainer(2,{indoor=true}).opening,7,"a trainer indoors")
T.eq(Theme.trainer(2,{indoor=true,attr=12}).opening,8,"a trainer on sand")
T.eq(Theme.trainer(2,{water=true}).opening,6,"a trainer on water")

local here={attr=4,zone=317}
T.same(row(Theme.wild(504,here,1)),{1128,1148,0},"grass")
T.same(row(Theme.wild(504,{attr=6,zone=317},2,true)),{1129,1148,1},"a pair in dark grass")
T.same(row(Theme.wild(504,here,3)),{1129,1148,31},"rustling grass")
T.same(row(Theme.wild(550,{water=true,zone=317},4)),{1128,1148,2},"water")
T.same(row(Theme.wild(550,{attr=0,zone=317},6)),{1128,1148,2},"fishing")
T.same(row(Theme.wild(551,{attr=12,zone=230},1)),{1128,1148,4},"sand")
T.same(row(Theme.wild(527,{attr=10,zone=214},1)),{1129,1148,3},"Victory Road")
T.same(row(Theme.wild(643,here)),{1140,1148,32},"Reshiram")
T.same(row(Theme.wild(494,here)),{1144,1148,31},"Victini")
T.same({Theme.meeting(2),Theme.meeting(39),Theme.meeting(37)},{1114,1127,1114},"spotted by a trainer")

local function at(zone,x,y,kind,options)
  g.player.map,g.player.x,g.player.y,g.player.rail=g.field:mapName(zone),x,y,nil
  return Theme.at(g,kind,options or {})
end
T.eq(at(26,5,5,"trainer",{trainerId=1}).opening,7,"a house is indoors")
T.eq(at(317,20,20,"trainer",{trainerId=1}).opening,5,"Route 1 is outdoors")
T.same(row(at(317,20,20,"trainer",{facilityTrainer={}})),{1131,1149,9},"the Battle Subway")

g.player.starter=495
g.player.party={g.battle.data:mon(495,50)}
T.check(g.battle:begin(g.player,"trainer",{trainerId=1})~=false,"battle starts")
T.eq(g.battle.theme.song,Theme.trainer(g.battle.opponent.class).song,"a battle without a field keeps the class's song")
local Encounter=require("src.core.game5.Encounter")
local seen={}
for class=0,102 do for _,ground in ipairs({{},{water=true},{indoor=true},{attr=11}}) do
  seen[Theme.trainer(class,ground).opening]=true
end end
for id=494,649 do for _,ground in ipairs({{},{water=true},{attr=4},{attr=11}}) do
  seen[Theme.wild(id,ground).opening],seen[Theme.wild(id,ground,2,true).opening]=true,true
end end
seen[Theme.facility().opening]=true
local ticks={[0]=176,176,240,348,268,176,196,266,206,312,[23]=408,[28]=486,[30]=346,[32]=208,[33]=258,[34]=268,[35]=226}
for opening in pairs(seen) do
  local scene=Encounter.new(g,opening)
  local want=ticks[opening] or opening<28 and (opening>22 and 408 or 388) or opening==29 and 486 or 186
  T.eq(math.floor(scene.duration*60+0.5),want,"length of opening "..opening)
end
local cheren=Encounter.new(g,10)
T.same({cheren.cues[1][1],math.floor(cheren.cues[1][2]*60+0.5)},{1402,98},"Cheren's first sound")
T.finish()
