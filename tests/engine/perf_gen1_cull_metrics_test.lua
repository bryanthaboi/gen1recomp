_G.love = require("tests.love_stub")
local O = require("src.world.OverworldController")
local calls, width, tilt = 0, 160, false
local game = {save={},renderer={beginUprightPass=function() end,endUprightPass=function() end,worldViewSize=function()
  calls=calls+1
  return width,144
end}}
for i=1,100 do
  local k,v=debug.getupvalue(O.drawWorld,i)
  if k=="Game" then debug.setupvalue(O.drawWorld,i,game) end
  if k=="Tilt" then v.active=function() return tilt end end
end
local function noop() end
local w = setmetatable({
  player={cellX=0,cellY=0,px=0,py=0,update=noop},
  camera={x=0,y=0,follow=noop},map={renderer={drawBorderFill=noop,draw=noop},isGrassCell=noop},
  ghosts={},neighbors={},scriptMoves={},runner={update=noop,isRunning=function() return true end},
  drainPendingScripts=noop, updateParallel=noop, onSlopeMap=noop, updateScriptMoves=noop,
  sgbWorldZones=noop, applyPendingSpawnResets=noop, billboard=function(_,_,_,_,_,_,_,draw) draw() end,
},{__index=O})
local function measure(n)
  local updated, drawn={},{}
  w.entities,w.npcs={},{}
  for i=1,n do
    local npc={cellX=0,cellY=0,px=0,py=i,wanders=true,
      update=function() table.insert(updated,i) end, draw=function() table.insert(drawn,i) end}
    w.entities[i],w.npcs[i]=npc,npc
  end
  calls=0
  w:update(1/60)
  local updates=calls
  calls=0
  w:drawWorld()
  assert(#updated==n and #drawn==n)
  for i=1,n do assert(updated[i]==i and drawn[i]==i) end
  return updates,calls
end
for _,upright in ipairs({false,true}) do
  tilt=upright
  local a,b=measure(1)
  local c,d=measure(10)
  assert(a==c and b==d, ("update/draw %d/%d vs %d/%d"):format(a,b,c,d))
end
for _,p in ipairs({{-4,-4},{5,4},{-5,0,true},{6,0,true},{0,5,true},{0,-5,true}}) do
  assert(w:oamCulled({cellX=p[1],cellY=p[2]}) == (p[3] or false))
end
local e={cellX=6,cellY=0,moving=true,targetX=5,targetY=0}
assert(not w:oamCulled(e))
e.moving=false
w.scriptMoves={{entity=e}}
assert(not w:oamCulled(e))
w.scriptMoves={}
w.battleOamKeep=e
assert(not w:oamCulled(e) and w:oamCulled(w.npcs[1]))
w.battleOamKeep=nil
assert(w:oamCulled(e))
width=320
assert(not w:oamCulled(e))
local function seen(x)
  local up, dr = false, false
  local npc={cellX=x,cellY=0,px=x*16,py=0,wanders=true,
    update=function() up=true end, draw=function() dr=true end}
  w.entities,w.npcs={npc},{npc}
  w:update(1/60)
  w:drawWorld()
  return up, dr
end
for _,upright in ipairs({false,true}) do
  tilt=upright
  for _,step in ipairs({{160,false},{320,true},{160,false}}) do
    width=step[1]
    local up,dr=seen(6)
    assert(up==step[2] and dr==step[2],
      ("tilt %s width %d update %s draw %s"):format(tostring(upright),width,tostring(up),tostring(dr)))
  end
end
