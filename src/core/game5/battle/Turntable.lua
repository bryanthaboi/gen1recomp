-- ov094/btlv_stage.c 0x021f6560. A rotation battle stands on a/0/1/1[86], and
-- the first third of clip 87 brings the next Pokémon to the front.
local Model=require("src.core.game4.title.Model")
local Joints=require("src.core.game4.title.Joints")
local Camera=require("src.core.game5.battle.Camera")
local Turntable={frames=60}
local path="a/0/1/1"
local clips=setmetatable({},{__mode="k"})
-- The centers of both turntables, five units from each Pokémon.
local center={[true]=12,[false]=-13}

function Turntable.model(cart) return Model.new(cart:member(path,86)) end

function Turntable.clip(cart)
  clips[cart]=clips[cart] or Joints.new(cart:member(path,87))
  return clips[cart]
end

-- The clip's tick, and the way it turns: 1 brings the third place to the front.
function Turntable.way(e) return e.swapped[e.source]==3 and 1 or -1 end

function Turntable.tick(b,back)
  local e=b.effect
  if not e or e.kind~="rotate" or b.elapsed<0 then return 0 end
  local own=false
  for _,mon in ipairs(b.allies) do own=own or mon==e.source end
  if own~=back then return 0 end
  local t=math.min(Turntable.frames,math.floor(b.elapsed*60+1e-6))
  return t*Turntable.way(e)%Turntable.clip(b.cart).frames
end

-- Where a Pokémon that leaves a lane is on the circle.
function Turntable.place(b,back,from)
  local e=b.effect
  local t=math.min(Turntable.frames,math.max(0,math.floor(b.elapsed*60+1e-6)))
  local pose=Turntable.clip(b.cart):sample(t,0)
  local angle=math.atan2(pose[3],pose[1])*Turntable.way(e)
  local start=Camera.slotWorld(back,from,3,3)
  local x,z=start.x,start.z-center[back]
  local cos,sin=math.cos(angle),math.sin(angle)
  return x*cos+z*sin,start.y,center[back]+z*cos-x*sin
end

return Turntable
