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
local function transport()
  visit("zone:143",15,26)
  T.eq(assert(g.field:objectAt(p,15,6)).id,0,"fresh visit restores Marshal")
  g:walk("up")
  settle()
  T.check(p.x==15 and p.y==12 and p.vars[0x4000]==1,"room transport")
  T.eq(assert(g.field:objectAt(p,15,8)).id,0,"Marshal advances once")
end
transport()
g:quickSave()
assert(g.hint=="Game saved",g.hint)
g:quickLoad()
assert(g.player~=p and g.hint=="Game loaded",g.hint)
p=g.player
T.check(p.vars[0x4000]==1 and g.field:objectAt(p,15,8).id==0,"reload retains transport and pose")

local opponents={
  {563,"563,593,478,426,623,609"},
  {565,"319,510,560,452,553,625"},
  {564,"286,539,538,454,620,534"},
  {566,"518,561,437,579,576,376"},
}
for i,room in ipairs(League.rooms) do
  if room.zone==143 then
    transport()
    for _=1,3 do g:walk("up") settle() end
    T.check(p.x==15 and p.y==9,"unobstructed approach on the next visit")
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
