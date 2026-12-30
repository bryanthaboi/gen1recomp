-- Prepared postgame fixture. Let the scripts choose each trainer and
-- initialize the real roster. Supply only the four room battle callbacks.
local path=os.getenv("BLACK_ROM")
if not path then print("Black League rematch skipped (set BLACK_ROM)") return end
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

-- Start with a completed first challenge and the castle's hidden actors.
-- Run only the common return event, without the battles or credits.
local p=g.player
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(497,75)
require("src.core.game5.script.Opening").sync(p)
p.vars[0x40a1],p.vars[0x40a2],p.vars[0x40b6]=1,1,5
for _,flag in ipairs({595,596,599,600,0x969,0x96a,0x96b,0x96c}) do p.flags[flag]=true end
g:place({map="zone:278",x=16,y=40,dir="up"})
assert(Script.clearEvent(g))
assert(require("src.core.game5.Lifecycle").firstClear(g))
p=assert(require("src.core.game5.Persistence").read(g))
g.player=p
T.check(p.postgame and p.flags[0x960] and not p.flags[599] and p.vars[0x40a2]==3,
  "return unlocks rematches and reveals the Champion")
T.check(League.allDefeated(p),"previous wins are still present before visiting the League")

local function settle()
  for _=1,2400 do
    assert(not g.scriptError,g.scriptError)
    if g.mode=="battle" or not g.script and not g.motion then return end
    if g.mode=="dialogue" then g:press("a") else g:step(1/60) end
  end
  error("stuck in "..g.mode.." at "..p.map)
end
local function visit(map,x,y)
  g:place({map=map,x=x,y=y,dir="up"})
  g:event(function() assert(Script.enter(g,g.field:zone(map),true)) end)
  settle()
end
local function roster(id,species,level)
  local b=g.battle
  T.check(g.mode=="battle" and b.opponent and b.opponent.id==id,"selected trainer "..id)
  local ids={}
  for i,mon in ipairs(b.foes) do
    ids[i]=mon.id
    assert(mon.level==level+(i==6 and 2 or 0),"unexpected level for trainer "..id)
  end
  T.eq(table.concat(ids,","),species,"rematch party "..id)
end

visit("zone:136",32,49)
for _,flag in ipairs(League.winFlags) do T.check(not p.flags[flag],"entrance clears "..flag) end
T.check(p.flags[0x960] and p.vars[0x40a1]==1,"League reset retains first admission")
visit("zone:137",31,50)

-- Member 286 entry 2 advances the leader by two tiles. A new visit
-- must start from the map record, while a reload keeps the moved pose.
local function up(n)
  for _=1,n do g:walk("up") settle() end
end
local function failedEntry()
  local x,y,rail=p.x,p.y,p.rail
  local reset
  -- Fail after the local reset, before the room has initialized.
  g.cart=setmetatable({member=function(_,archive,index)
    if archive=="a/0/5/7" and index==287 then
      reset=g.field:objectAt(p,15,6).id==0
      error("missing room setup")
    end
    return cart:member(archive,index)
  end},{__index=cart})
  g:walk("up")
  for _=1,120 do
    if g.scriptError then break end
    g:step(1/60)
  end
  g.cart=cart
  assert(reset and g.scriptError and g.scriptError:find("missing room setup",1,true))
  g.scriptError=nil
  settle()
  T.check(p.map=="zone:137" and p.x==x and p.y==y and p.rail==rail,"failed visit returns to ramp")
  local leader=p.services.objects["zone:143"][0]
  T.check(leader.x==15 and leader.y==8 and leader.dir=="down","failed visit restores previous pose")
end
local function transport(retry)
  local room=League.rooms[4]
  g:place({map="zone:137",x=room.joint.x,y=room.joint.y,dir="up"})
  for _=1,8 do
    if type(g.field:step(p,"up"))=="table" then break end
    up(1)
  end
  assert(p.rail==room.rail and g.field:step(p,"up").map==room.map)
  if retry then failedEntry() end
  up(1)
  T.check(p.map==room.map and p.x==15 and p.y==29 and not p.rail,"room doorway landing")
  T.eq(assert(g.field:objectAt(p,15,6)).id,0,"fresh visit restores Marshal")
  up(4)
  T.check(p.x==15 and p.y==12 and p.vars[0x4000]==1,"room transport")
  T.eq(assert(g.field:objectAt(p,15,8)).id,0,"Marshal advances once")
  up(3)
  T.check(p.x==15 and p.y==9 and p.dir=="up" and g.field:objectAt(p,p.x,p.y-1).id==0,
    "unobstructed approach facing Marshal")
end
transport()
g:quickSave()
assert(g.hint=="Game saved",g.hint)
g:quickLoad()
assert(g.player~=p and g.hint=="Game loaded",g.hint)
p=g.player
T.check(p.vars[0x4000]==1 and p.y==9 and g.field:objectAt(p,15,8).id==0,"reload retains transport and pose")

local function revisit()
  -- An unrelated actor in the entrance hall also uses index zero.
  p.services.objects["zone:136"]={[0]={x=30,y=48,dir="down"}}
  transport(true)
  local guard=p.services.objects["zone:136"][0]
  T.check(guard.x==30 and guard.y==48 and guard.dir=="down","unrelated actor survives retry")
end

local opponents={
  {563,"563,593,478,426,623,609"},
  {565,"319,510,560,452,553,625"},
  {564,"286,539,538,454,620,534"},
  {566,"518,561,437,579,576,376"},
}
for i,room in ipairs(League.rooms) do
  if room.zone==143 then
    revisit()
  else
    visit(room.map,room.leader.x,room.leader.y+1)
  end
  g:interact()
  settle()
  roster(opponents[i][1],opponents[i][2],71)
  g.battle.result="win"
  g:resume("win")
  settle()
  T.check(p.flags[room.flag] and p.vars[League.returnVar]==League.returnValue,"return pad "..i)
  if room.zone==143 then
    for _=1,3 do g:walk("right") settle() end
  else
    p.x,p.y=room.returnPad.x,room.returnPad.y+1
    g:walk("up")
    settle()
  end
  T.check(p.map=="zone:137" and p.x==31 and p.y==48 and not p.vars[League.returnVar],
    "return clears the local pad variable "..i)
  for j,flag in ipairs(League.winFlags) do
    assert((not not p.flags[flag])==(j<=i),"unexpected win state "..flag)
  end
  if i>=3 then
    for _=1,3 do g:walk("up") settle() end
    g:interact()
    settle()
    if i==3 then T.check(p.map=="zone:137" and p.y==45,"three rematches leave the gate closed")
    else T.check(p.map=="zone:138" and p.x==30 and p.y==83,"four rematches open the gate") end
  end
end

-- Check the actual trigger, not a direct call to member 288 entry 3.
-- Stop at trainer selection. The Hall of Fame has its own fixture.
visit("zone:144",16,13)
T.eq(assert(g.field:objectAt(p,16,8)).id,2,"Champion present")
g:walk("up")
settle()
T.check(p.y==12 and not g.script,"castle scene does not run again")
g:walk("up")
settle()
roster(407,"617,626,621,584,589,637",75)
T.finish("Black League rematch")
