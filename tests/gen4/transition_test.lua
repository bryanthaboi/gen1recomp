local T=require("tests.harness").suite("HeartGold wild battle transition")
local Transition=require("src.core.game4.battle.Transition")
local game={player={map=33,x=10,z=11},world={}}
local tile=2
function game.world:tile(map,x,z)
  assert(map==game.player.map and x==game.player.x and z==game.player.z)
  return tile
end
local headless=Transition.new(game)
T.check(not headless:update(1),"input stays blocked while the wipe is running")
T.check(headless:update(1),"a skipped second advances to the battle")

local previous=love
local current,stack,drawn,released,rects,color
local function noop() end
love={graphics={
  newCanvas=function(w,h)
    assert(w==512 and h==384)
    return {setFilter=noop,release=function() released=released+1 end}
  end,
  push=function() stack=current end,pop=function() current=stack end,
  setCanvas=function(image) current=image end,
  origin=noop,setScissor=noop,setShader=noop,setBlendMode=noop,
  draw=function(data) drawn=data end,
  scale=function(scale) assert(scale==2) end,
  setColor=function(...) color={...} end,
  rectangle=function(_,x,y,w,h) rects[#rects+1]={x,y,w,h} end,
}}
game.canvas={}
for _,night in ipairs({false,true}) do
  for _,cave in ipairs({false,true}) do
    released=0
    tile=cave and 0x108 or 2
    local transition=Transition.new(game)
    transition.night=night
    T.check(drawn==game.canvas and transition.image~=drawn and not current,"snapshot and restore render target")
    T.eq(transition.cave,cave,"terrain ignores elevation and collision flags")
    for frame=0,54 do
      rects={}
      if frame>0 then assert(not transition:update(1/30)) end
      transition:draw()
      assert(drawn==transition.image)
      if frame==7 or frame==17 then
        local v=night and 0 or 1
        T.same(color,{v,v,v,1},"flash peak at tick "..frame)
      elseif frame==5 then T.eq(color[4],5/16,"integer brightness ramp")
      elseif frame==12 then T.eq(color[4],0,"return to snapshot between flashes")
      elseif frame==26 then
        if cave then
          T.same(rects[1],night and {236,172,8,8} or {12,12,8,8},"first diagonal")
          T.same(rects[2],night and {204,172,8,8} or {44,12,8,8},"alternate diagonal")
        else
          T.same(rects[1],{night and 236 or 12,0,8,32},"top row")
          T.same(rects[2],{night and 12 or 236,160,8,32},"mirrored bottom row")
        end
      elseif frame==34 and not cave then
        T.same(rects[17],{night and 12 or 236,32,8,32},"next row reverses direction")
      elseif frame==52 then
        local seen={}
        for _,r in ipairs(rects) do
          local x,y,w,h=unpack(r)
          local index=x/32+y/32*8
          assert(w==32 and h==32 and index>=0 and index<48 and not seen[index])
          seen[index]=true
        end
        T.eq(#rects,48,"full black before the battle starts")
      end
    end
    T.check(transition:update(1/30) and transition:update(0) and released==1,"finish and release exactly once")
  end
end
-- The lower screen fades in eight updates, to white by day and black at night.
do
  local on
  game.dualScreen,game.bottom=true,{}
  game.screen=function(_,i) on=i end
  local rectangle=love.graphics.rectangle
  local seen
  love.graphics.rectangle=function(_,x,y,w,h)
    if on==2 then seen={color[1],color[4],x,y,w,h} end
  end
  for _,night in ipairs({false,true}) do
    released=0
    local transition=Transition.new(game)
    transition.night=night
    T.check(transition.lower,"a picture of both screens")
    for frame=0,54 do
      if frame>0 then transition:update(1/30) end
      seen=nil
      transition:draw()
      local level=({[0]=0,[2]=0,[3]=1/8,[6]=.5,[10]=1,[30]=1})[frame]
      if level then T.same(seen,{night and 0 or 1,level,0,0,256,192},"lower screen at update "..frame) end
      T.eq(on,frame>=52 and on or 1,"back to the upper screen")
    end
    T.check(transition:update(1/30) and released==2,"both pictures are given back")
  end
  love.graphics.rectangle=rectangle
  game.dualScreen=nil
end
love=previous
T.finish()
