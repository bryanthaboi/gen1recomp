-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/tohjo_test.lua
-- The way from New Bark Town over Route 27, the Tohjo Falls and Route 26 to the
-- gate below the Victory Road, and the top of a waterfall: the water over the
-- path behind it, the ride down by itself, and edges that are open on the map.
-- The maps are opened for this test even while the region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Tohjo Falls")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  local region=Maps.region[id]
  if region=="tohjo" or region=="silver" or region=="cliffs" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local check,eq=T.check,T.eq

local TOWN,ROUTE27,FALLS,ROUTE26,GATE=60,31,126,30,299
local WATERFALL,RISING=127,7
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}

-- weak: nobody knows the move.
local function start(map,x,z,dir,travel,change,weak)
  local p=goldenrod(0,155)
  for badge=2,RISING do Profile.giveBadge(p,badge) end
  p.map,p.x,p.z,p.dir,p.travel=map,x,z,dir or "up",travel
  p.vars[tostring(0x4081)]=3 -- Ho-Oh has gone, and the way east is free
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    s.order[#s.order+1]=b.."/"..i
    if os.getenv("TRACE") then print("",b.."/"..i,(text:gsub("%s+"," "))) end
  end})
  r.order={}
  local mon=r.p.party[1]
  mon.moves[3],mon.pp["57"]=57,15
  if not weak then mon.moves[4],mon.pp[tostring(WATERFALL)]=WATERFALL,15 end
  return r
end
local function heard(r)
  local list=table.concat(r.order," ")
  r.order={}
  return list
end

-- 1. The water over the edge at Tohjo, above the path behind it.
local r=start(FALLS,27,14,"up","surf",nil)
r:talk()
check(r:at(FALLS,27,12) and r.p.y==152,"at the top")
r.game.adopted=nil
check(r:continue() and r.p.y==152 and r.p.travel=="surf","Continue comes back on the water")
check(r:press("left") and r:at(FALLS,26,12) and r.p.y==152 and r.p.travel=="surf","along the edge")
r:press("left")
check(not r:press("left") and r:at(FALLS,25,12),"which ends at the rock, high over the path")
check(r:press("up") and r:at(FALLS,25,11),"up the river")
r:press("down")
local w=r.w
check(w:canStand(FALLS,27,12,nil,{y=152,travel="surf"}) and w:canStand(FALLS,27,12,nil,{y=64}),"both floors can be stood on")
check(not w:canStand(FALLS,27,12,nil,{y=64,travel="surf"}) and not w:canStand(FALLS,27,12,nil,{y=152}),
  "each in its own way")
r=start(FALLS,24,12,"right")
check(r:press("right") and r:at(FALLS,25,12) and r.p.y==64 and not r.p.travel,"on foot the path leads behind the falls")
check(not r:press("up") and not r:press("down"),"and nowhere else")

-- 2. Down without a word, as a ride and not as a step.
r=start(FALLS,27,14,"up","surf")
r:talk()
heard(r)
r.p.repel=10
r.game:walk("down")
check(r.game.motion and r.game.motion.card,"it is a scene of its own")
for _=1,96 do r.game:updateMotion(1/30) end
check(r.game.motion and r:at(FALLS,27,12),"96 updates long")
r.game:updateMotion(1/30)
check(not r.game.motion and r:at(FALLS,27,14) and r.p.y==8,"and then in the pool")
check(heard(r)=="" and r.p.repel==10,"no question, no banner and no step")
r=start(FALLS,27,14,"up","surf")
r:talk()
r.p.badgeSet["7"]=nil
check(r:press("down") and r:at(FALLS,27,14),"which nobody asks a Badge for")
r=start(FALLS,27,14,"up","surf")
r:talk()
r.p.party[1].moves[4]=nil
check(not r:press("down") and r:at(FALLS,27,12),"but somebody has to know the move")
-- By touch: a tap on the falls from the edge, and from below the question.
local Route=require("src.core.game4.field.Route")
local function tap(run,x,z)
  local pick=Route.pick
  function Route.pick() return {map=FALLS,x=x,z=z} end
  run.game.scene.project,run.game.scene.view=function() end,{ground=0}
  Route.tap(run.game,0,0)
  Route.pick=pick
  if run.game.motion then run.game:updateMotion(5) end
  run:drain()
end
r=start(FALLS,27,14,"left","surf")
tap(r,27,13)
check(r:at(FALLS,27,12) and heard(r)=="211/24 211/25","a tap from below asks")
r.p.dir="left"
tap(r,27,14)
check(r:at(FALLS,27,14) and heard(r)=="","one from the edge goes down")
r=start(FALLS,26,14,"up","surf")
r:talk()
r.game.scene.view={ground=0}
local way=Route.plan(r.game,{map=FALLS,x=26,z=12,y=152,travel="surf"},{map=FALLS,x=26,z=16})
check(way.short,"but no tapped way leads over it")

-- 3. Falls that the map leaves open: water up to the edge.
for _,place in ipairs({{122,17,25},{122,23,54},{151,125,378},{151,98,382}}) do
  local map,x,z=unpack(place)
  local name=map.." "..x..","..z
  r=start(map,x,z,"down","surf",nil,true)
  check(r:press("down") and r:at(map,x,z+1),"over the edge at "..name)
  check(not r:press("down") and r:at(map,x,z+1),"but not down without the move")
  check(r:press("right") and r:at(map,x+1,z+1),"along it")
  r.game.adopted=nil
  check(r:continue(),"where a save can be made")
  r=start(map,x,z,"down","surf")
  r:press("down")
  check(r:at(map,x,z+2),"with it the water takes the player down")
end

-- 4. New Bark Town to the gate, on the water and up both falls.
local function plan(run,map,x,z)
  local p,w=run.p,run.w
  local function id(s) return s.map.."/"..s.x.."/"..s.z.."/"..(s.y or 0).."/"..(s.travel or "") end
  local first={map=p.map,x=p.x,z=p.z,y=w:height(p.map,p.x,p.z,p.y),travel=p.travel}
  local queue,seen,at={first},{[id(first)]=true},1
  while queue[at] do
    local s=queue[at]
    at=at+1
    if s.map==map and s.x==x and s.z==z then
      local list={}
      while s.prev do table.insert(list,1,s);s=s.prev end
      return list
    end
    for _,dir in ipairs({"up","down","left","right"}) do
      local d=delta[dir]
      local n=w:step(s.map,s.x,s.z,dir,true,nil,s)
      local asks
      if n then n.travel=not (n.warp or n.land) and s.travel or nil
      elseif not s.travel then
        n=w:canSurf(s.map,s.x,s.z,dir,s.y)
        if n then n.travel,asks="surf",true end
      elseif dir=="up" and (w:tile(s.map,s.x+d[1],s.z+d[2]) or 0)%256==19 then
        n={map=s.map,x=s.x,z=s.z-2,y=w:height(s.map,s.x,s.z-2,0x10000),travel="surf"}
        asks=true
      end
      if n and not seen[id(n)] then
        seen[id(n)]=true
        n.prev,n.press,n.asks=s,dir,asks
        queue[#queue+1]=n
      end
    end
  end
  error(("No way to %d %d,%d from %d %d,%d"):format(map,x,z,p.map,p.x,p.z))
end
local function walk(run,map,x,z)
  for _=1,30 do
    if run:at(map,x,z) then return true end
    for _,s in ipairs(plan(run,map,x,z)) do
      if s.asks then run:talk(s.press) else run:press(s.press) end
      if not run:at(s.map,s.x,s.z) then break end
    end
  end
  error(("Missed %d %d,%d: at %d %d,%d"):format(map,x,z,run.p.map,run.p.x,run.p.z))
end
r=start(TOWN,699,399,"right")
walk(r,ROUTE27,737,404)
eq(heard(r),"211/14 211/15 369/0 369/1","out of New Bark Town on the water, and somebody greets the player in Kanto")
eq(r:var(0x408A),1,"once")
r:press("left")
walk(r,FALLS,45,19)
check(heard(r):gsub("211/1[45] ","")=="211/24 211/25","one Waterfall leads up in the Tohjo Falls, and the water down again")
walk(r,ROUTE27,755,395)
heard(r)
walk(r,ROUTE26,910,297)
check(not r:flag(2513),"the League can't be flown to yet")
walk(r,GATE,11,17)
heard(r)
r:press("up")
eq(heard(r).." "..r:var(0x4110),"361/0 1","the guard has seen the eight Badges")
check(r:flag(2513),"and now it can")
walk(r,GATE,9,8)
heard(r)
r:press("left")
check(heard(r)=="361/2" and r:at(GATE,9,8),"the way to Mt. Silver is shut")
walk(r,GATE,13,8)
r:press("right")
check(heard(r)=="361/5" and r:at(GATE,13,8),"and so is the one to Kanto")
r.game.adopted=nil
check(r:continue(),"Continue keeps all of it")
T.finish()
