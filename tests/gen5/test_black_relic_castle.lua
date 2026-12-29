-- Prepared map fixtures only. No campaign slot, badges or story flags.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Relic Castle skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness")
require("src.core.GameVersion").set("black")
local Save=require("src.core.SaveData")
assert(Save.persistenceFs()==love.filesystem)
Save.setActiveSlot("black","slot1")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Sand=require("src.core.game5.field.RelicCastle")
local Story=require("src.core.game5.Story")
local Script=require("src.core.game5.script.Script")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local field,p=g.field,g.player
p.stage,p.starter,p.name=5,495,"Test"
p.party[1]=g.battle:mon(497,50)
local function place(id,x,y)
  g:place({map=field:mapName(id),x=x,y=y,dir="down"})
  assert(field:tile(p,x,y)=="floor")
end

place(160,19,15)
T.eq(Sand.height(field,p,16,14),-12,"inner slope")
T.eq(Sand.height(field,p,14,16),-4,"outer slope")
T.eq(Sand.height(field,p,16,15),-16,"center")
T.eq(Sand.height(field,p,18.5,15),0,"lip")
T.eq(field:triggerAt(p,6,18).script,6,"west stairs story gate")
local centers,edges=0,0
for id=160,164 do
  local z=field:zone(field:mapName(id))
  for _,t in ipairs(z.triggers) do
    if t.width==5 then
      place(id,t.x+2,t.y+2)
      for x=t.x,t.x+4 do
        for y=t.y,t.y+4 do
          if field:attribute(p,x,y)==124 then
            local center=x==p.x and y==p.y
            assert((field:triggerAt(p,x,y,false)==t)==center)
            assert(field:triggerAt(p,x,y,true)==t)
            assert(Sand.falls(field,p,x,y,false)==center and Sand.falls(field,p,x,y,true))
            if center then centers=centers+1 else edges=edges+1 end
          else
            assert(field:tile(p,x,y)=="wall" and not Sand.falls(field,p,x,y,true))
          end
        end
      end
    end
  end
end
T.eq(centers,10,"walking falls")
T.eq(edges,238,"walking rim cells")
place(161,19,19)
T.eq(field:triggerAt(p,20,19).script,3,"story event beside stairs")
place(163,8,23)
T.check(Sand.pitAt(field,p,10,21)~=Sand.pitAt(field,p,11,21),"touching pits")

-- Terrain-only return from the lower landing. Resolve each step and
-- staircase through Field, including one-way ledges on successive floors.
local function steps(dir,n)
  for _=1,n do
    local kind,x,y=field:step(p,dir)
    if kind=="wall" then kind,x,y=field:ledge(p,x,y) end
    assert(kind=="floor" and not field:triggerAt(p,x,y,false))
    p.x,p.y,p.dir=x,y,dir
  end
end
local function stairs(dir,id)
  local target=field:step(p,dir)
  assert(type(target)=="table" and target.map==field:mapName(id))
  g:place(target)
  T.eq(field:tile(p,p.x,p.y),"floor","return to "..id)
end
place(165,14,24)
steps("up",5)
steps("left",1)
steps("up",1)
steps("left",4)
steps("up",9)
steps("left",3)
steps("up",2)
stairs("right",164)
for i,count in ipairs({3,2,2,4}) do
  steps("right",count)
  stairs("right",164-i)
end
steps("down",4)
T.check(p.x==24 and p.y==11 and not field:ledge(p,24,10),"downward ledge only")
steps("down",12)
stairs("down",158)
place(161,20,6)
steps("down",1)
T.check(p.x==20 and p.y==8 and not field:ledge(p,20,7),"second downward ledge")

local function settle(id,x,y,frames)
  local landing=false
  for i=1,frames do
    assert(not g.scriptError,g.scriptError)
    assert(field.sand and g.script and not g:quickSaveAllowed())
    local u,v,h=Sand.position(field)
    if i==1 then
      g:press("a")
      assert(select(3,Sand.position(field))==h)
    elseif i==frames-39 then
      landing=p.map==field:mapName(id) and u==x and v==y and h==250
    elseif i==frames-19 then
      assert(h==187.5)
    end
    g:step(1/30)
  end
  assert(not g.scriptError,g.scriptError)
  T.check(landing and p.x==x and p.y==y and p.dir=="down","landing "..id.." "..x..","..y)
  T.check(not field.sand and not g.cover and g:quickSaveAllowed(),"control after "..frames.." ticks")
end

local function drop(id,x,y,tx,ty,drift)
  place(id,x,y)
  assert(Story.step(g,{x=x,y=y-1,running=drift~=nil}))
  settle(id+1,tx,ty,73+(drift or 0))
end
-- The same initial approach walks safely over both rims, or starts
-- sinking on the first step if B was held when movement began.
local function left(running)
  if running then g:keypressed("x") g:step(1/60) end
  g:walk("left")
  assert(g.motion and g.motion.from.running==running)
  if running then g:keyreleased("x") end
  for _=1,18 do
    g:step(1/60)
    if not g.motion then return end
  end
  error("step did not finish")
end
place(160,19,15)
left(true)
T.check(p.x==18 and field.sand,"running fall on first contact")
settle(161,15,11,193)
place(160,19,15)
left(false)
left(false)
T.check(p.x==17 and g:quickSaveAllowed(),"walkable inner rim")
left(false)
settle(161,15,11,73)
drop(160,17,16,15,11,60)
drop(160,7,14,10,10)
drop(161,26,16,22,17)
drop(162,16,13,27,9)
drop(162,11,22,21,19)
drop(163,4,15,13,14)
drop(163,13,20,21,19)
drop(163,8,23,15,21)
drop(163,19,25,26,26)

-- Exercise both real command records without setting a progression
-- variable or starting the separate arrival cutscene in member 330.
local r=require("src.import.gen5.Binary").reader(cart:member("a/0/5/7",328))
local commands=require("src.core.game5.script.Commands")
for _,row in ipairs({{0x38,26},{0x46,24}}) do
  place(164,9,21)
  local s=setmetatable({g=g,zone=field:zone(p.map),object=field:triggerAt(p,9,21),
    entry=1,member=328,r=r,pc=row[1]+2},Script)
  assert(r.u16(row[1])==0xc1)
  g:event(function() commands[0xc1](s) end)
  settle(165,14,row[2],73)
  T.check(s.target.id==165 and not Sand.uses(p),"script owns arrival")
end

-- A blocked destination must fail before the first animation tick.
place(160,16,15)
local tile=field.tile
function field:tile(probe,x,y,...)
  if probe.map=="zone:161" and x==15 and y==11 then return "actor" end
  return tile(self,probe,x,y,...)
end
local ok,err=Script.run(g,field:zone(p.map),1,field:triggerAt(p,16,15))
field.tile=tile
T.check(not ok and err:find("Blocked sand landing",1,true) and not field.sand
  and p.map=="zone:160","blocked transfer rolls back")
T.finish("Black Relic Castle")
