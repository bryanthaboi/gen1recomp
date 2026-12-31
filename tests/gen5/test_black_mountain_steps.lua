-- Prepared collision paths. Use the actual map setup scripts on entry.
-- Story triggers are identified here and played by the progression driver.
local source=os.getenv("BLACK_ROM")
if not source then return end
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black mountain steps")
local Script=require("src.core.game5.script.Script")
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local p={map="zone:337",x=146,y=224,stage=5,season=4,flags={},vars={}}
local g={player=p,cart=cart,field=field}

local function enter(t)
  p.map,p.x,p.y,p.dir=t.map,t.x,t.y,t.dir
  assert(Script.enter(g,field:zone(p.map),true))
  T.eq(field:tile(p,p.x,p.y),"floor","safe landing in "..p.map)
end
local function cross(dir,id,x,y)
  local t=field:step(p,dir)
  assert(type(t)=="table",p.map.." expected doorway at "..p.x..","..p.y)
  T.same({t.map,t.x,t.y},{field:mapName(id),x,y},"arrival in "..id)
  enter(t)
end
local function walk(...)
  for i=1,select("#",...),2 do
    local x,y=select(i,...)
    assert(x==p.x or y==p.y)
    local dir=x<p.x and "left" or x>p.x and "right" or y<p.y and "up" or "down"
    for _=1,math.abs(p.x-x)+math.abs(p.y-y) do
      local kind,tx,ty=field:step(p,dir)
      assert(kind=="floor" or kind=="grass",p.map.." blocked "..dir.." from "..p.x..","..p.y)
      p.x,p.y,p.dir=tx,ty,dir
    end
    T.check(p.x==x and p.y==y,"walk to "..x..","..y)
  end
end

-- The approach stops at the rival event. The separate stair fixture
-- begins at the cave's real entry anchor, without changing story flags.
p.vars[0x40b4]=1
cross("up",198,146,223)
walk(146,211,145,211,145,210,144,210,144,208)
T.eq(field:triggerAt(p,p.x,p.y).script,2,"mountain approach")
enter(assert(field:warp(p,200,0)))
walk(4,52)
T.eq(field:triggerAt(p,p.x,p.y).script,1,"interior event")
walk(4,50,5,50,5,48,16,48)
cross("right",199,14,47)
walk(14,43,12,43,12,37,9,37,9,24,11,24,11,18,14,18,14,13,20,13,20,20,24,20,24,21,42,21,42,15,43,15)
cross("up",201,56,28)
T.check(not p.flags[840] and not field:warp(p,201,3),"winter actor blocks dry route")
walk(56,10)
cross("up",202,42,5)
T.check(not field:warp(p,202,1) and not field:warp(p,202,2),"both lower doors occupied")
walk(49,5,49,6,50,6,50,13,52,13)
T.eq(field:triggerAt(p,p.x,p.y).script,1,"exit event")
walk(60,13,60,14)
cross("right",113,171,208)
walk(171,207,173,207,173,206,176,206,176,196,184,196)
T.eq(field:tile(p,184,195).map,"zone:115","Center available")

-- The reverse warp lands on the opposite side of the snowbank.
walk(176,196,176,206,173,206,173,207,171,207,171,208)
cross("left",202,60,14)
walk(60,13,50,13,50,6,49,6,49,5,42,5)
cross("down",201,56,10)
walk(56,28)
cross("down",199,43,15)
walk(42,15,42,21,34,21,34,20,29,20,29,13,14,13,14,18,11,18,11,24,9,24,9,37,12,37,12,43,14,43,14,47)
cross("left",200,16,48)
walk(5,48,5,50,4,50,4,60)

-- Reuse the same cached zones to detect a season leaking into another visit.
for _,season in ipairs({1,2,3,4}) do
  p.season=season
  local winter=season==4
  local mountain={map="zone:199",season=season,x=42,y=13}
  T.eq(field:tile(mountain,42,13),winter and "floor" or "wall","snowbank collision")
  for i=0,3 do
    T.eq(field:cell(mountain,i%2,math.floor(i/2)),(winter and 396 or 330)+i,"mountain matrix")
  end
  local city={map="zone:113",season=season}
  T.eq(field:cell(city,5,6),winter and 194 or 64,"western city")
  T.eq(field:cell(city,6,6),winter and 195 or 65,"eastern city")
  T.eq(field:cell(city,5,5),winter and 196 or 66,"northern city")
  T.eq(field:cell(city,4,6),63,"neighbor unchanged")
  enter(assert(field:warp(p,201,2)))
  T.eq(not not field:warp(p,201,3),not winter,"setup selects lower door availability")
end
T.finish()
