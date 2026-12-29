-- Prepared lobby visit. Real field controls, scripts and trainer battles,
-- with a private in-memory party and no story or defeat flags supplied.
local path=os.getenv("BLACK_ROM")
if not path then print("Black lifts skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local T=require("tests.harness")
local Lifts=require("src.core.game5.field.Lifts")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
math.randomseed(1756)
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p=g.player
p.stage,p.starter,p.name=5,495,"Test"
p.party={g.battle:mon(497,100)}
g:place({map="zone:98",x=9,y=4,dir="up"})

local function state()
  return table.concat({p.map,p.x,p.y,p.liftHeight or 0,g.mode,g.scriptError or ""}," ")
end
local function tick()
  g:update(1/60)
  assert(not g.scriptError,state())
end
local function press(key)
  require("tests.support.black_turn")(g,key)
  g:keypressed(key)
  g:keyreleased(key)
  tick()
end
local function settle()
  for _=1,16000 do
    if g.mode=="field" and not g.motion and not g.script then return end
    if g.mode=="dialogue" or g.mode=="confirm" then press("z")
    elseif g.mode=="battle" then
      local b=g.battle
      if b.mode=="message" and b.duration>0 then tick()
      elseif b.mode=="moves" then
        local slot
        for i,m in ipairs(b.hero.moves) do
          if b:canUse(b.hero,m) and b:move(m.id).power>0 then slot=i break end
        end
        press(b.cursor==assert(slot,state()) and "z" or "right")
      else press("z") end
    else tick() end
  end
  error("busy "..state())
end
local function walk(x,y)
  assert(x==p.x or y==p.y)
  while x~=p.x or y~=p.y do
    local dx,dy=x-p.x,y-p.y
    local dir=dx>0 and "right" or dx<0 and "left" or dy>0 and "down" or "up"
    local before=math.abs(dx)+math.abs(dy)
    press(dir)
    settle()
    assert(math.abs(x-p.x)+math.abs(y-p.y)==before-1,state().." blocked "..dir)
  end
end
local function switch(script,height)
  local x,y=p.x,p.y
  local obj=g.field:objectAt(p,x,y-1)
  T.eq(obj and obj.script,script,"panel "..state())
  press("up")
  press("z")
  settle()
  T.eq(p.liftHeight,height,"stop "..state())
  T.check(not g.field.liftMotion and g.field:tile(p,p.x,p.y)=="floor","safe landing")
  if script>=2 and script<=13 then T.check(p.x==x and p.y==y,"no lateral displacement") end
end

switch(1,800)
T.check(p.map=="zone:97" and p.x==17 and p.y==25,"upper arrival")
switch(17,800)
walk(13,25)
switch(16,nil)
T.check(p.map=="zone:98" and p.x==5 and p.y==4,"return to lobby")
walk(9,4)
switch(1,800)
T.eq(g.field:tile(p,15,23),"actor","upper passage occupied")
T.eq(g.field:tile(p,15,5),"wall","leader inaccessible above")
walk(22,25)
switch(3,640)
T.eq(g.field:tile(p,20,24),"actor","trainer rides down after stepping onto the platform")
T.eq(Lifts.actorLevel(g.field,p,g.field:zone(p.map).actors[22]),640,"trainer shares the stop")
switch(3,640)
T.eq(g.field:tile(p,17,25),"wall","absent adjacent platform")
T.eq(g.field:objectAt(p,17,24),nil,"other deck control hidden")
walk(18,25)
switch(2,800)
walk(22,25)
switch(3,640)
walk(19,25)
walk(19,21)
walk(18,21)
switch(4,800)
T.eq(g.field:tile(p,19,19),"actor","upper cone")
walk(22,21)
switch(5,640)
walk(21,21)
walk(21,19)
walk(7,19)
walk(7,23)
walk(9,23)
walk(9,25)
walk(12,25)
switch(7,480)
walk(13,25)
switch(8,640)
T.eq(g.field:tile(p,16,23),"actor","middle cone")
walk(17,25)
switch(9,480)
walk(11,25)
walk(11,21)
walk(8,21)
switch(10,800)
walk(10,21)
walk(10,19)
walk(15,19)
walk(15,21)
walk(16,21)
switch(13,-944)
T.eq(g.field:tile(p,16,22),"wall","rear post travels with lift")
walk(15,21)
walk(15,6)
T.eq(g.field:objectAt(p,15,5).script,1,"leader reachable")
T.check(not p.badges[5],"no automatic badge")
walk(15,21)
walk(14,21)
switch(12,800)
T.eq(Lifts.ground(g.field,p,14,21),800,"returned to upper walkways")

-- Reverse the route before defeating the leader. No badge shortcut.
walk(15,21)
walk(15,19)
walk(10,19)
walk(10,21)
walk(12,21)
switch(11,480)
walk(11,21)
walk(11,25)
walk(8,25)
switch(6,640)
walk(9,25)
walk(9,23)
walk(7,23)
walk(7,19)
walk(21,19)
walk(21,21)
walk(19,21)
walk(19,25)
walk(18,25)
switch(2,800)
walk(13,25)
switch(16,nil)
T.eq(p.map,"zone:98","full return without badge")
T.finish("Black lifts")
