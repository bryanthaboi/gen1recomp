-- The Town Map, overlay 72, and Fly.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Town Map skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local TownMap=require("src.core.game5.menu.TownMap")
local Services=require("src.core.game5.Services")
local Menu=require("src.core.game5.menu.Services")
local Profile=require("src.core.game5.Profile")
local Inventory=require("src.core.game5.Inventory")
local field=require("src.core.game5.Field").new(cart)
local battle=require("src.core.game5.Battle").new(cart)
local text=require("src.core.game5.Text").new(cart)

local p=Profile.new()
p.name,p.stage,p.starter,p.townMap="Metro",5,498,true
p.party={battle:mon(521,40)}
p.map,p.x,p.y,p.dir="town",782,750,"down"
local g={player=p,field=field,battle=battle,text=text,cart=cart,time=0,effects={}}
g.audio={effect=function(_,id) g.effects[#g.effects+1]=id end}
function g:say(line) self.line=line end
function g:music() end
function g:place(t) p.map,p.x,p.y,p.dir,p.rail=t.map,t.x,t.y,t.dir,t.rail end
function g:event(fn,...)
  self.script,self.mode=coroutine.create(fn),"field"
  assert(coroutine.resume(self.script,self,...))
end
function g:resume(value)
  assert(coroutine.resume(self.script,value))
  if coroutine.status(self.script)=="dead" then self.script,self.mode=nil,"field" end
end
local function ticks(n,held)
  for _=1,n do
    g.time=g.time+1/60
    Menu.update(g,1/60,held or {})
  end
end
local function place(zone)
  for _,v in ipairs(TownMap.places(cart)) do if v.zone==zone then return v end end
end

local places=TownMap.places(cart)
T.eq(#places,61,"places on the map")
local flights=0
for _,v in ipairs(places) do if v.fly then flights=flights+1 end end
T.eq(flights,16,"places with a landing")
T.eq(TownMap.name(g,place(28)),"Castelia City","a place takes its zone's name")
T.check(Inventory.usable(cart,442),"the Town Map can be used from the Bag")

T.eq(TownMap.current(g).zone,389,"the town is the current place")
p.map="bedroom"
T.eq(TownMap.current(g).zone,389,"a room belongs to its town")
p.map=field:mapName(264)
T.eq(TownMap.current(g).zone,136,"zone 264 counts as the League")
p.map="town"

T.check(TownMap.hidden(p,place(235)),"Liberty Garden is hidden without the pass")
p.services={visited={},claimed={},care={},objects={},tickets={liberty=true}}
T.check(not TownMap.hidden(p,place(235)),"the pass shows Liberty Garden")
T.check(TownMap.hidden(p,place(147)),"Unity Tower stays hidden before a visit")

Services.visit(g,1000000)
T.eq(#Services.destinations(g),1,"only the home town can be reached")

local rows,here,open=TownMap.rows(g),0,0
for _,row in ipairs(rows) do
  if row.current then here=here+1 T.eq(row.map,"town","the current row is the home town") end
  if row.fly then open=open+1 end
end
T.eq(#rows..","..here..","..open,"60,1,1","rows for other screens")

g:event(function() TownMap.open(g) end)
local s=g.service
T.eq(s.place.zone,389,"the cursor starts at the player")
ticks(4,{up=true})
T.eq(s.cy,147,"the cursor slows as it leaves a place")
T.check(s.place and s.place.zone==317,"holding up reaches Route 1")
ticks(30)
T.check(s.place and s.place.zone==317,"the cursor stays on the road")
local x,y=s.cx,s.cy
T.eq(math.abs(x-s.place.snapX)+math.abs(y-s.place.snapY),0,"the cursor settles on a place")
Menu.press(g,"select")
ticks(10)
T.eq(s.zoom,2,"Select zooms in")
T.check(s.x>0 and s.y>0,"the larger map follows the cursor")
Menu.tap(g,100,80)
local before=s.x
TownMap.drag(g,140,80)
T.eq(s.x,before-40,"dragging pans the larger map")
Menu.press(g,"select")
ticks(10)
T.eq(s.x+s.y,0,"zooming out returns to the whole map")
Menu.press(g,"b")
T.check(not g.service and g.mode=="field","B closes the map")

-- Fly from the map.
local function fly(zone)
  g:event(Menu.fly)
  s=g.service
  local v=place(zone)
  Menu.tap(g,v.snapX,v.snapY)
  Menu.tap(g,v.snapX,v.snapY)
end
p.party[1].moves={{id=19,pp=10}}
fly(28)
T.check(g.service and p.map=="town","a city not visited can't be picked")
Menu.press(g,"b")
p.flags[2484]=true
fly(28)
T.eq(p.map,field:mapName(28),"a visited city can be reached")
p.services.visited[214]=true
fly(214)
T.check(p.map==field:mapName(214) and p.rail==0 and p.x==5,"Victory Road lands on its rail")
T.check(Profile.valid(p,field,battle),"the landing can be saved")

g.cart={archive=function() error("missing") end,member=function() error("missing") end}
g:event(function() TownMap.open(g) end)
T.check(g.line:find("re-import",1,true)~=nil,"an older import asks for a new one")
T.finish("Black Town Map")
