-- Prepared terrain fixtures, independent of campaign progress. The test
-- filesystem holds the entire save and no badges or event flags are set.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Victory Road skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness")
require("src.core.GameVersion").set("black")
local Save=require("src.core.SaveData")
assert(Save.persistenceFs()==love.filesystem)
Save.setActiveSlot("black","slot1")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Road=require("src.core.game5.field.VictoryRoad")
local Data=require("src.core.game5.field.RailData")
local Profile=require("src.core.game5.Profile")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p,field=g.player,g.field
p.stage,p.starter,p.name=5,495,"Test"
p.party[1]=g.battle:mon(497,50)

-- A northbound approach to each open doorway must hit the badge
-- trigger first. The script suite exercises the actual conversations.
for i=0,7 do
  local q={map=field:mapName(356+i),vars={},flags={}}
  local z=field:zone(q.map)
  local script=cart:member("a/0/5/7",z.script)
  T.check(not p.badges[i+1] and script:find(string.char(0xd5,0,16,128,i,0),1,true),
    "gate reads missing badge "..(i+1))
  for x=13,17 do
    local t=field:triggerAt(q,x,8)
    T.check(field:tile(q,x,8)=="floor" and t and t.script==2 and t.var==0x4000,
      "guarded gate "..i.." distance "..x)
  end
  T.check(field:tile(q,12,7)=="wall" and field:tile(q,18,7)=="wall","closed sides "..i)
end

local map=field:mapName(214)
local function probe(rail,x,y)
  return {map=map,rail=rail,x=x,y=y,flags={},vars={}}
end
local data=assert(field:railData(map))
local open,occupied=0,0
for rail=0,data.count-1 do
  local line=data.lines[rail]
  local half=math.floor(line.width/2)
  for x=0,line.length-1 do
    for y=-half,half do
      local attr=Data.tile(data,rail,x,y)
      if attr==160 or attr==161 then
        local q=probe(rail,x,y)
        local kind,tx,ty,r,_,_,m=field:step(q,"down")
        if field:objectAt(q,x,y) then
          occupied=occupied+1
          T.check(kind=="wall" and not m,"occupied slope")
        else
          open=open+1
          local _,h=Data.point(data,rail,x,y)
          local _,th=Data.point(data,r,tx,ty)
          T.check(kind=="floor" and m and m.victory=="slide" and th<h
            and field:tile(q,tx,ty,r)=="floor" and q.rail==rail and q.x==x and q.y==y,
            "lower floor from path "..rail.." at "..x)
        end
      end
    end
  end
end
T.same({open,occupied},{66,3},"all cliff approaches")
local demo=assert(Road.drop(field,field:zone(map).actors[5]))
T.same(demo.target,{rail=13,x=7,y=-1},"demonstration lands beside the trigger")
T.eq(demo.duration,16/30,"demonstration ticks")
local near=probe(21,5,2)
local slide=assert(Road.drop(field,near))
T.same(slide.target,{rail=13,x=6,y=-1},"adjacent slide")
T.eq(field:triggerAt(probe(13,6,-1),6,-1).script,4,"demonstration trigger")
local east=probe(27,5,2)
local descent=assert(Road.drop(field,east))
T.same(descent.target,{rail=19,x=7,y=-1},"second slope attribute")
T.same(Road.drop(field,probe(20,1,2)).target,{rail=12,x=2,y=-2},"western slope")
T.eq(Road.drop(field,probe(21,5,1)),nil,"no early slide")
T.eq(Road.drop(field,probe(0,6,1)),nil,"ordinary edge")
local function at(q,r,x,y) return q.rail==r and q.x==x and q.y==y end
for _,t in ipairs({0,0.5,1}) do
  slide.elapsed=slide.duration*t
  local x,h,z=Road.position(field,slide)
  local _,top=Data.point(data,21,5,2)
  local _,bottom=Data.point(data,13,6,-1)
  T.check(x==33.5 and h<=top and h>=bottom and z>=37.5 and z<=44.5,"slide sample "..t)
end
local function jump(q,dir,r,x)
  local _,_,_,_,_,_,m=field:step(q,dir)
  T.check(m and m.ledge and at(m.target,r,x,q.y),"directional jump "..dir)
  local back=dir=="right" and "left" or "right"
  T.eq(field:step(probe(r,x,q.y),back),"wall","no reverse jump")
end
jump(probe(1,0,0),"left",0,9)
jump(probe(0,0,0),"right",0,2)

-- An obstruction appearing after launch cannot move the player or
-- redirect them onto another path beneath the selected floor.
east.services={objects={[map]={[8]={x=7,y=-1,rail=19}}}}
T.eq(Road.drop(field,east),nil,"blocked destination")
T.check(Road.finish({player=east,field=field},descent) and at(east,27,5,2),"late obstruction")

-- Enter from a real cave anchor and let Game5 commit one landing. No
-- player coordinates change while the fall is in progress.
g:place(assert(field:warp(p,214,0)))
T.check(at(p,15,5,-1),"cave door")
local function walk(dir)
  g:walk(dir)
  local m=assert(g.motion,dir)
  local steps=g.steps
  for _=1,120 do
    assert(not g:quickSaveAllowed())
    if m.victory then assert(at(p,m.from.rail,m.from.x,m.from.y)) end
    g:step(1/60)
    if not g.motion then
      assert(not g.scriptError and g.steps==steps+1)
      return m
    end
  end
  error("motion did not finish")
end
for _=1,3 do walk("down") end
T.check(at(p,15,5,2) and g:quickSaveAllowed(),"walk up to lip")
local fall=walk("down")
T.check(fall.victory=="slide" and at(p,2,6,-2) and g:quickSaveAllowed(),"slide locks until landing")
g:quickSave()
assert(g.hint=="Game saved",g.hint)
walk("down")
g:quickLoad()
T.check(g.player~=p and g.hint=="Game loaded" and at(g.player,2,6,-2),"restore signed landing")
p=g.player
local invalid=setmetatable({x=1,y=0,rail=0},{__index=p})
T.check(not Profile.valid(invalid,field,g.battle),"no save on a ledge")
for _=1,10 do walk("left") end
T.check(at(p,0,9,-2),"walk back over the eastern lip")
g:walk("right")
T.check(not g.motion and at(p,0,9,-2),"cannot climb back over lip")
local gate=assert(field:warp(p,214,14))
local back=field:step(gate,"down")
T.check(back.map=="zone:364" and back.x==15 and back.y==4,"return to gatehouse")
local cave=assert(field:warp(p,214,12))
local inside=field:step(cave,"up")
T.check(inside.map=="zone:222" and inside.x==18 and inside.y==20,"reverse trip into cave")
T.eq(field:step(probe(nil,6,1),"down"),"wall","exterior requires path coordinates")
for x=2,4 do
  local summit=probe(60,x,-2)
  local kind,tx,ty,r=field:step(summit,"up")
  local trigger=field:triggerAt(summit,tx,ty)
  T.check(kind=="floor" and r==60 and ty==-3 and trigger and trigger.script==1,
    "summit reaches scripted exit "..x)
  summit.vars[trigger.var]=1
  T.eq(field:step(summit,"up"),"wall","no exit without active script")
end
g:reset()
T.finish("Black Victory Road")
