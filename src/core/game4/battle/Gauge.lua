-- The row of six Balls that shows how a party is doing (party_gauge.c). Both
-- sides have one while two trainers face each other, and an opponent has one
-- again for a moment before the next Pokémon comes. Times are 30 Hz ticks on
-- the clock of the battle. Whoever starts a gauge says when.
local Art = require("src.core.game4.UiArt")
local Gauge = {}
local floor, min, max = math.floor, math.min, math.max

-- Side 1 comes from the right and side 2 from the left. x is where the arrow
-- and the first Ball end up, over where the first Ball bounces back from.
local sides = {
  {dir=-1,arrowFrom=352,arrow=224,from=276,x=162,over=156,y=114},
  {dir=1,arrowFrom=-96,arrow=32,from=-20,x=94,over=100,y=50},
}
local quick, slow = 18, 6
local start, arrive, blank = 1809, 1810, 1811

local function age(battle,at) return floor((battle.time-at)*30+1e-6) end

-- How everyone in a party is, by place: 0 well, 1 ill, 2 fallen, 3 nobody.
-- Eggs are left out.
local function states(list,from,to,out)
  local n=from
  for _,mon in ipairs(list) do
    if not mon.egg and n<=to then
      out[n]=mon.hp==0 and 2 or mon.status and 1 or 0
      n=n+1
    end
  end
  for i=n,to do out[i]=3 end
end
function Gauge.states(battle,side)
  local lines,out=battle:lineup(side),{}
  if lines[2] then states(lines[1],1,3,out) states(lines[2],4,6,out)
  else states(lines[1] or {},1,6,out) end
  return out
end

-- When the Ball in a place comes to its first halt. The last to do so, the
-- sixth, sends all of them back to where they stay.
local function halts(row,i)
  local far=row.over-row.dir*15*(i-1)
  return 3*(i-1)+5+math.ceil(math.abs(far-row.from)/quick),far
end

-- after: ticks from now. slot is for one of a side's two places in a battle
-- that goes on, where there is no bouncing.
function Gauge.show(battle,side,after,slot)
  if not battle.animated then return end
  local row=sides[side]
  battle.gauges=battle.gauges or {}
  battle.gauges[side]={states=Gauge.states(battle,side),at=battle.time+(after or 0)/30,
    quick=slot~=nil,rise=slot==1 and battle.double and 36 or 0,ready=halts(row,6),heard={}}
end

-- A gauge that is done leaves the way it came or, if it was quick, fades.
function Gauge.hide(battle,side)
  local g=battle.gauges and battle.gauges[side]
  if g and not g.off then g.off=battle.time end
end

-- Whether one is there that still has to go.
function Gauge.waits(battle,side)
  local g=battle.gauges and battle.gauges[side]
  return g~=nil and not g.off
end

-- Task_ShowPokeball and Task_HidePokeball: where the Ball in a place is, and
-- how far it has turned.
function Gauge.ball(battle,side,i)
  local g,row=battle.gauges[side],sides[side]
  local t,rest=age(battle,g.at),row.x-row.dir*16*(i-1)
  local x,turn
  if g.quick then
    local n=min(t,math.ceil(math.abs(rest-row.from)/quick))
    x,turn=row.from+row.dir*quick*n,n
    if row.dir*(x-rest)>=0 then x,turn=rest,0 end
  else
    local wait,_,far=3*(i-1)+5,halts(row,i)
    local n=max(0,t-wait)
    x,turn=row.from+row.dir*quick*n,n
    if row.dir*(x-far)>0 then x=far end
    if t>g.ready then
      local back=slow*(t-g.ready)
      x,turn=far-row.dir*back,(g.ready-wait)-(t-g.ready)
      if back>=math.abs(rest-far) then x,turn=rest,0 end
    end
  end
  local off=g.off and age(battle,g.off)
  if off and not g.quick then x=x+row.dir*12*max(0,off-4-3*(i-1)) end
  return x,row.y-g.rise,turn%8
end

function Gauge.arrow(battle,side)
  local g,row=battle.gauges[side],sides[side]
  local x=row.arrowFrom+row.dir*quick*max(0,age(battle,g.at)+1)
  if row.dir*(x-row.arrow)>0 then x=row.arrow end
  local off=g.off and age(battle,g.off)
  if off and not g.quick then x=x+row.dir*4*max(0,off-4) end
  return x,row.y+6-g.rise
end

-- Sixteen steps, after a moment for the ones that also move.
function Gauge.alpha(battle,side)
  local g=battle.gauges[side]
  if not g.off then return 1 end
  return max(0,min(16,16-(age(battle,g.off)-(g.quick and 0 or 4))))/16
end

-- The sounds, and the end of it.
function Gauge.advance(battle)
  local played={}
  local function sound(id)
    if battle.audio and not played[id] then battle.audio:effect(id) end
    played[id]=true
  end
  for side=1,2 do
    local g=battle.gauges[side]
    local t=g and age(battle,g.at) or -1
    if t>=0 then
      if not g.heard[0] then g.heard[0]=true sound(start) end
      for i=1,g.quick and 0 or 6 do
        if not g.heard[i] and t>=halts(sides[side],i) then
          g.heard[i]=true
          sound(g.states[i]==3 and blank or arrive)
        end
      end
      if Gauge.alpha(battle,side)==0 then battle.gauges[side]=nil end
    end
  end
end

local function cell(battle,ui,index)
  ui.gaugeCells=ui.gaugeCells or {}
  ui.gaugeCells[index]=ui.gaugeCells[index]
    or Art.cell(battle.cart,"a/0/0/8",0x154,0x155,index,0x6E,nil,2)
  return ui.gaugeCells[index]
end

function Gauge.draw(g,battle,ui)
  for side=1,2 do
    local gauge=battle.gauges[side]
    if gauge and battle.time>=gauge.at then
      g.setColor(1,1,1,Gauge.alpha(battle,side))
      cell(battle,ui,side==1 and 26 or 25)(Gauge.arrow(battle,side))
      for i=1,6 do
        local x,y,turn=Gauge.ball(battle,side,i)
        local state=gauge.states[i]
        -- Their Balls roll the other way.
        if side==2 then turn=-turn%8 end
        cell(battle,ui,state==3 and 24 or 8*state+turn)(x,y)
      end
      g.setColor(1,1,1)
    end
  end
end

return Gauge
