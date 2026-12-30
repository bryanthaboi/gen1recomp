-- Prepared isolated field fixture. No earned save or progression flags.
local path=os.getenv("BLACK_ROM")
if not path then print("Black ice Gym skipped (set BLACK_ROM)") return end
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
local Ice=require("src.core.game5.field.IceGym")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p,field=g.player,g.field
p.stage,p.starter,p.name=5,495,"Test"
p.party[1]=g.battle:mon(497,100)
g:place(assert(field:warp(p,114,0)))
T.check(p.x==17 and p.y==62 and p.dir=="up","Gym entry anchor")
local clips,rides={},{}
local function observe()
  local turn=field.iceTurn
  if turn then
    clips[turn.clip]=true
    assert(not g:quickSaveAllowed())
  end
  local m=g.motion
  if not m then return end
  assert(not g:quickSaveAllowed())
  if m.ice then
    rides[m.ice]=true
    assert(p.x==m.from.x and p.y==m.from.y)
    local x,y,h=Ice.position(field,p,m)
    assert(x>=0 and x<64 and y>=0 and y<64 and h==h)
  end
end
local function state()
  return table.concat({p.map,p.x,p.y,p.dir,g.mode,g.scriptError or ""}," ")
end
local function press(k)
  require("tests.support.black_turn")(g,k)
  g:keypressed(k)
  g:keyreleased(k)
  g:step(1/60)
end
local function settle()
  for _=1,16000 do
    observe()
    assert(not g.scriptError,state())
    if not g.motion and not g.script and g.mode=="field" then return end
    if g.mode=="dialogue" or g.mode=="confirm" then press("z")
    elseif g.mode=="battle" then
      local b=g.battle
      if b.mode=="message" and b.duration>0 then g:step(1/60)
      elseif b.mode=="moves" then
        local slot
        for i,m in ipairs(b.hero.moves) do
          if b:canUse(b.hero,m) and b:move(m.id).power>0 then slot=i break end
        end
        press(b.cursor==assert(slot,state()) and "z" or "right")
      else press("z") end
    else g:step(1/60) end
  end
  error("busy "..state())
end

local function reload(index,id,x,y)
  T.eq(p.vars[0x4001+index],1,"switch "..index)
  T.check(g:quickSaveAllowed() and not field.iceTurn,"controls released")
  g:quickSave()
  assert(g.hint=="Game saved",g.hint)
  g:quickLoad()
  T.check(g.player~=p and g.hint=="Game loaded","reload primary")
  p=g.player
  T.eq(p.vars[0x4001+index],1,"switch retained")
  T.eq(assert(field:objectAt(p,x,y)).id,id,"rotated obstacle retained")
end
local function walk(keys,x,y)
  for key in keys:gmatch(".") do
    press(({u="up",d="down",l="left",r="right"})[key])
    settle()
  end
  T.check(p.x==x and p.y==y,state().." expected "..x..","..y)
end
walk("uu",11,58)
walk("r",22,58)
T.eq(field:attribute(p,p.x,p.y),0,"dry floor stops slide")
walk("rru",24,57)
walk("uuuul",23,53)
reload(0,3,19,54)
walk("r",24,53)
walk("l",23,53)
T.eq(p.vars[0x4001],0,"return first switch")
walk("r",24,53)
walk("l",23,53)
walk("l",22,47)
walk("r",23,47)
walk("rrrrrr",29,47)
-- An actor occupying the far landing after launch must cancel the
-- crossing without dispatching a fresh script at the origin.
press("right")
assert(g.motion and g.motion.ice)
local tile=field.tile
function field:tile(player,x,y,...)
  if x==45 and y==47 then return "actor" end
  return tile(self,player,x,y,...)
end
local steps=g.steps
settle()
T.check(p.x==29 and p.y==47 and g.steps==steps,"late obstacle preserves launch point")
field.tile=nil
walk("r",45,47)
walk("l",29,47)
walk("r",45,47)
walk("r",46,47)
walk("drr",52,48)
walk("urur",55,39)
walk("drrddl",59,49)
walk("u",59,41)
reload(1,6,55,42)
walk("ulll",48,39)
walk("ullllll",42,38)
T.eq(Ice.height(field,p.x,p.y),88,"top of western stairs")
walk("ll",25,38)
walk("r",41,38)
walk("l",25,38)
walk("ul",24,37)
walk("dllllll",10,37)
walk("ru",13,40)
walk("uruuuu",14,30)
walk("ur",15,29)
reload(2,9,17,32)
walk("rr",24,29)
walk("ld",21,26)
walk("uuullluul",17,19)
walk("uuuu",17,15)
T.eq(Ice.height(field,p.x,p.y),112,"leader platform")
for id=212,217 do T.check(p.defeatedTrainers[id],"sighted trainer "..id) end
T.check(not p.badges[7],"travel never awards a badge")
press("z")
settle()
T.check(p.badges[7] and p.vars[0x4097]==3,"leader event advances story")
walk("dddddddllllllll",9,22)
walk("l",15,61)
local count=0
for _ in pairs(rides) do count=count+1 end
T.eq(count,13,"eight redirects, four lane directions and exit slide")
T.check(clips[7] and clips[8] and clips[3] and clips[5] and clips[6],"button and turntable clips")
walk("rrd",17,62)
press("down")
settle()
T.check(p.map=="zone:113" and p.vars[0x4097]==4,"outside event")
T.check(p.flags[578],"Gym entrance clear")
walk("uu",17,62)
T.check(p.map=="zone:114" and p.badges[7],"re-enter through the door")
for id=1,3 do T.eq(p.vars[0x4000+id],nil,"fresh entry resets switch "..id) end
for _,id in ipairs({3,4,6,7,9,10}) do
  local a=field:zone(p.map).actors[id]
  T.eq(assert(field:objectAt(p,a.x,a.y)).id,id,"fresh entry restores obstacle "..id)
end
g:reset()
T.finish("Black ice Gym")
