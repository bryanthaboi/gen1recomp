-- The light of the day on the maps, a/0/1/3 and a/0/6/1.
local path=os.getenv("BLACK_ROM")
if not path then print("Black daylight skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black daylight")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Light=require("src.core.game5.field.Light")
local Clock=require("src.core.game5.Clock")

local date=Clock.date
local now={hour=0,min=0}
Clock.date=function() return now end
local town,room={area=2},{area=199,indoor=true}
local field={cart=cart,zone=function(_,map) return map=="town" and town or room end}
local p={map="town"}
local function at(hour,min,time)
  now.hour,now.min=hour,min
  return Light.current(field,p,4,time or 0)
end
local function shade(lamps,normal,mask)
  return table.concat(Light.level(lamps,mask or 1,{25,25,25},{31,31,31},{0,0,0},normal)," ")
end

for season=1,4 do T.eq(Light.member(field,town,season),31+season,"table of season "..season) end
local rows={
  {7,37,"12 12 22","19 19 31","27 27 31"},
  {12,0,"18 18 21","29 29 31","31 31 31"},
  {17,37,"19 16 12","31 26 19","31 31 27"},
  {20,50,"9 10 20","14 16 31","22 24 31"},
}
for _,row in ipairs(rows) do
  field.dayLight=nil
  local lamps=at(row[1],row[2])
  T.eq(table.concat(lamps[1].color," "),row[3],"first light at "..row[1])
  T.eq(shade(lamps,{0,1,0}),row[4],"ground at "..row[1])
  T.eq(table.concat(Light.person(lamps)," "),row[5],"people at "..row[1])
end

-- Levels of a white cap in the original, 9 to 15 of light 0.
for color,level in pairs({[9]=22,[10]=24,[11]=25,[12]=27,[13]=28,[15]=31}) do
  field.dayLight=nil
  local lamps=at(20,50)
  T.eq(Light.person(Light.paint(lamps,{color,color,color}))[1],level,"people under light "..color)
end

-- A new record comes in over 60 ticks of a thirtieth of a second.
field.dayLight=nil
local old=at(12,0,10)
local list=field.dayLight.list
local first=field.dayLight.index
local minute=12*60
while Light.pick(list,4,minute)==first do minute=minute+1 end
local hour,min=math.floor(minute/60),minute%60
local goal=list[Light.pick(list,4,minute)].lamps
T.same(at(hour,min,20)[1].color,old[1].color,"the light changes from where it was")
local half=at(hour,min,21)
for k=1,3 do
  local a,b=old[1].color[k],goal[1].color[k]
  local d=(b-a)/2
  T.eq(half[1].color[k],a+(d<0 and math.ceil(d) or math.floor(d)),"half way, channel "..k)
end
T.same(at(hour,min,22),goal,"the new light is complete")
T.same(at(hour,min,30),goal,"and stays")
p.map="room"
T.check(at(12,0,31)~=goal and field.dayLight.member~=33,"another area brings its own table")
Clock.date=date
T.finish()
