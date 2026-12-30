-- a/0/6/7[9]. The initial 3D throw, opening and suction hand off to
-- the 2D Ball actor. Keep the same tick clock for camera, SFX and art.
local UiArt=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
-- The two halves of the SPL opening play before the closing flash.
-- The drop starts on the 2D hand-off, 40 px above the platform.
local fall=186
local Capture={
  launch=10, open=60, absorb=88, close=124, fall=fall,
  bounces={fall+12,fall+35,fall+48},
  shakes={fall+99,fall+171,fall+248}, stars=fall+331,
}

-- When each shake starts and its sequence. A critical capture goes straight
-- to the third. The last is followed by the stars or the breakout.
local last=Capture.stars-Capture.shakes[3]
local usual={{Capture.shakes[1],1},{Capture.shakes[2],2},{Capture.shakes[3],3}}
local once={{Capture.shakes[1],3}}
function Capture.track(critical) return critical and once or usual end

function Capture.finish(critical)
  return critical and Capture.shakes[1]+last or Capture.stars
end

function Capture.duration(shakes,critical)
  -- The breakout branches skip the following shake and all three stars.
  if shakes==3 then return Capture.finish(critical)+32 end
  return critical and Capture.finish(critical) or Capture.shakes[shakes+1]
end

-- CmdStartParticleEffectConstOffset uses a 35-tick, five-unit arc from
-- (0,-2,10) towards the defender. BTLV_EFFVM_ParticleStartCallback adds
-- 2.4 in Y and 0x500 in Z to both endpoints, then rotates the local X
-- axis onto the direction of travel. Project through the moving camera.
local dx,dy,dz=1229/4096,2+1638/4096,-20
local distance=math.sqrt(dx*dx+dy*dy+dz*dz)
local tilt=dy/(distance+dx)
function Capture.flight(camera,age)
  local phase=math.pi*math.min(1,age/35)
  local f=(1-math.cos(phase))*0.5
  local h=5*math.sin(phase)
  return camera.at(dx*f-h*dy/distance,
    -2+9830/4096+dy*f+h*(1-dy*tilt/distance),
    10+0x500/4096+dz*f-h*dz*tilt/distance)
end

-- CmdStartClactPosTween displacements after the 40px drop. Retain the
-- brief holds while VM_Control runs each wait callback. The three
-- shake tracks have different wait counts (65/70/75) plus setup ticks.
local drops={
  {0,40},{12,0},{15,0},{19,8},{21,8},{24,10},{26,10},{29,8},{31,8},{35,0},
  {38,0},{39,3},{41,3},{42,4},{44,4},{45,3},{47,3},{48,0},
}
function Capture.height(tick)
  local age=tick-Capture.fall
  if age<=0 then return drops[1][2] end
  for i=2,#drops do
    local a,b=drops[i-1],drops[i]
    if age<=b[1] then return a[2]+(b[2]-a[2])*(age-a[1])/(b[1]-a[1]) end
  end
  return 0
end

function Capture.sequence(tick,shakes,critical)
  if tick<Capture.shakes[1] then return 4,math.max(0,tick-Capture.fall-1) end
  local track=Capture.track(critical)
  for i=critical and 1 or shakes,1,-1 do
    if tick>=track[i][1] then return track[i][2],tick-track[i][1] end
  end
  return 0,0
end

-- BTLV_EFFVM_CmdLoadClactFromPoke. Each Ball uses its own tiles and palette
-- with a shared set of cells and tracks. Each shake is its own sequence.
function Capture.actor(cart,ballId)
  local path="a/0/9/5"
  local bank=assert(Animation.nanr(UiArt.member(cart,path,130)))
  local cells={}
  -- The Dream Ball, 25, comes right after ball 16.
  local tiles=129+2*(ballId==25 and 17 or ballId or 4)
  local function cell(id)
    if not cells[id] then cells[id]=UiArt.cell(cart,path,tiles,129,id,tiles+1,0,2) end
    return cells[id]
  end
  return function(tick,shakes,x,ground,critical)
    local g=love.graphics
    local seq,age=Capture.sequence(tick,shakes,critical)
    local frame=Animation.frame(bank,seq,age)
    local light=1-math.min(1,math.max(0,(tick-Capture.finish(critical))/16))*0.5
    g.push()
    g.translate(x,ground)
    g.scale(0.69,0.30)
    g.setColor(0,0,0,0.48)
    cell(0)(0,0)
    g.pop()
    g.push()
    g.translate(x,ground-6-Capture.height(tick))
    g.scale(2826/4096,2826/4096)
    g.setColor(light,light,light)
    cell(frame.cell_id)(0,0)
    g.pop()
    g.setColor(1,1,1)
  end
end
return Capture
