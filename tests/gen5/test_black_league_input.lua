-- Prepared League input fixture. Only the first room's approach and return
-- are exercised here. All victories come from real scripted trainer fights.
local path=os.getenv("BLACK_ROM")
if not path then print("Black League input skipped (set BLACK_ROM)") return end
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
local Script=require("src.core.game5.script.Script")
local League=require("src.core.game5.field.League")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p,b,field=g.player,g.battle,g.field
p.stage,p.starter,p.name=5,495,"Test"
local lead=b:mon(635,100,31)
-- Retain two earlier level-up attacks from the supplied learnset.
for _,entry in ipairs(b.data:personal(lead.id).learn) do
  if entry.id==406 or entry.id==242 then
    lead.moves[entry.id==406 and 1 or 2]={id=entry.id,pp=b:move(entry.id).pp}
  end
end
p.party[1],p.party[2]=lead,b:mon(497,100,31)
local function key(button)
  require("tests.support.black_turn")(g,button)
  g:keypressed(button)
  g:keyreleased(button)
  g:step(1/60)
end
local function state()
  return table.concat({p.map,p.x,p.y,p.dir,g.mode,b.mode or "-",g.scriptError or ""}," ")
end
local function settle()
  for _=1,12000 do
    assert(not g.scriptError,state())
    if g:quickSaveAllowed() then return end
    if g.mode=="dialogue" or g.mode=="confirm" then key("z")
    elseif g.mode=="battle" then
      if b.mode=="message" then g:press("start")
      elseif b.mode=="ask" then key("x") -- Keep the lead for the next opponent.
      elseif b.mode=="moves" then
        local m=b.hero.moves[b.cursor]
        key(b:canUse(b.hero,m) and b:move(m.id).power>0 and "z" or "right")
      else key("z") end
    else g:step(1/60) end
  end
  error("busy "..state())
end
local function walk(dir,count)
  for _=1,count do
    key(dir)
    if g.motion then assert(not g:quickSaveAllowed()) end
    settle()
  end
end
local function here(id,x,y,rail)
  assert(p.map==field:mapName(id) and p.x==x and p.y==y and p.rail==rail,state())
  T.check(field:tile(p,x,y)=="floor",state())
end
local function reload()
  local before=p
  key("f1")
  assert(g.hint=="Game saved",g.hint)
  key("f2")
  p=g.player
  T.check(p~=before and g.hint=="Game loaded","reload primary")
  T.check(p.map==before.map and p.x==before.x and p.y==before.y and p.rail==before.rail
    and p.dir==before.dir,"retain exact position")
end
local function won(room)
  local spec=League.rooms[room]
  assert(b.opponent and b.opponent.id==spec.trainer and b.result=="win",state())
  T.check(p.flags[spec.flag] and p.vars[0x400a]==555,"victory activates pad "..room)
end

-- Start at a prepared entrance anchor. Member 272 initializes the door
-- flag. Courtyard entry consumes it and runs the closing animation.
g:place(assert(field:warp(p,136,1)))
g:event(function() assert(Script.enter(g,field:zone(p.map),true)) end)
settle()
assert(p.flags[0x165])
key("up")
for _=1,20 do
  if field.scriptProp then break end
  g:step(1/60)
end
local door=assert(field.scriptProp,state())
T.check(door.id==294 and door.frames==13 and not p.flags[0x165],"door starts on arrival")
T.eq(League.propFrame(p,door,294,13,door.started),0,"first door frame")
for _=1,25 do g:step(1/60) end
T.check(field.scriptProp==door and not g:quickSaveAllowed(),"hold door through last frame")
T.eq(League.propFrame(p,door,294,13,g.time),12,"last door frame")
g:step(1/60)
T.check(not field.scriptProp and g:quickSaveAllowed(),"release door after 13 frames")
here(137,31,50)
T.eq(p.returnPoint,12,"courtyard return point")

-- Prepare three prior wins by invoking the supplied leader entries in
-- isolation. Never set victory flags, the pad variable or battle results.
for room=2,4 do
  local spec=League.rooms[room]
  g:place({map=spec.map,x=spec.afterX,y=spec.afterY,dir="up"})
  local z=field:zone(p.map)
  Script.resetLocal(p,z)
  local actor=z.actors[spec.leader.id]
  g:event(function() assert(Script.run(g,z,actor.script,actor)) end)
  settle()
  won(room)
  assert(Script.run(g,z,5))
  T.eq(League.propFrame(p,nil,114,21,0.5),15,"active pad "..room)
end

g:event(require("src.core.game5.Story").warp,assert(field:warp(p,137,0)))
settle()
here(137,31,50)
walk("up",5)
here(137,31,45)
assert(not League.allDefeated(p))
key("z")
T.eq(g.mode,"dialogue","statue rejects three wins")
settle()
here(137,31,45)
walk("down",3)
walk("left",8)
walk("up",3)
here(137,23,45)
walk("up",2)
here(137,1,0,1)
reload()
walk("up",4)
here(140,15,29)
walk("up",4)
here(140,15,13)
T.check(p.vars[0x4000]==1 and not field:triggerAt(p,18,8),"transport before pad activation")
T.eq(League.propFrame(p,nil,114,21,0.5),0,"inactive pad")
reload()
walk("up",4)
here(140,15,9)
key("z")
settle()
won(1)
T.eq(League.propFrame(p,nil,114,21,0.7),0,"pad loops after 21 frames")
walk("right",3)
walk("up",1)
here(137,31,48)
T.check(League.allDefeated(p) and (p.vars[0x400a] or 0)==0,"return clears only local pad state")
reload()
T.eq(p.returnPoint,12,"return point survives reload")
walk("up",3)
key("z")
settle()
here(138,30,83)
T.check(p.dir=="down" and League.allDefeated(p),"statue descends after the fourth win")
T.finish("Black League input")
