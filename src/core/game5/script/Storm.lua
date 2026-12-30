-- Overlay 21 +0x49e40 to +0x49f30: a storm Pokémon flies along a track
-- of a/2/0/3 that starts from the point the camera looks at.
local Scenes=require("src.core.game5.Scenes")
local Binary=require("src.import.gen5.Binary")
local Storm={}
local archive="a/2/0/3"

local function float(r,at)
  local n=r.u32(at)
  if n==0 or n==2147483648 then return 0 end
  local sign=n>=2147483648 and -1 or 1
  local exponent=math.floor(n/8388608)%256
  return sign*(1+n%8388608/8388608)*2^(exponent-127)
end

local yaws={[0]="down",[90]="right",[180]="up",[270]="left"}
function Storm.track(cart,member)
  local r=Binary.reader(cart:member(archive,member))
  local count,frames=r.u32(0),{}
  assert(r.size==8+count*36,"Missing or damaged storm data. Please re-import Black.")
  for i=1,count do
    local at=8+(i-1)*36
    frames[i]={x=float(r,at+24)/16,lift=float(r,at+28),y=float(r,at+32)/16,dir=yaws[float(r,at+16)]}
  end
  return frames
end

function Storm.install(C)
  C[0x15b]=function(s)
    local id,p=s:value(),s.g.player
    local pose=s.g.field:pose(p)
    local at=pose and pose.pan and pose.pan.t>0 and pose.pan or p
    s.storm={id=id,x=at.x,y=at.y}
  end
  C[0x15d]=function(s)
    assert(s.storm,"missing storm Pokémon").path=Storm.track(s.g.cart,s:value())
  end
  C[0x15e]=function(s)
    local storm=assert(s.storm and s.storm.path and s.storm,"missing storm track")
    Scenes.field(s.g,{script=s.r,commands={{id=storm.id,path=storm.path,x=storm.x,y=storm.y}}})
    storm.path=nil
  end
  -- A resident keeps the place where the last track ended.
  C[0x15c]=function(s) s.storm=nil end
end

return Storm
