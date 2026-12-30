-- pokeblack/asm/unk_020055F8.s:169
local Rng={}
local state

function Rng.seed(a,b,c,d) state={a%65536,(b or 0)%65536,(c or 0)%65536,(d or 0)%65536} end
function Rng.state() return state and {state[1],state[2],state[3],state[4]} end

local function step()
  if not state then
    local roll=math.random
    Rng.seed(roll(0,65535),roll(0,65535),roll(0,65535),roll(0,65535))
  end
  local a,b,c,d=state[1],state[2],state[3],state[4]
  local x=a*0x8965+0x9ec3
  local y=b*0x8965+a*0x6c07+0x26+math.floor(x/65536)
  local z=c*0x8965+b*0x6c07+a*0x8b65+math.floor(y/65536)
  local w=d*0x8965+c*0x6c07+b*0x8b65+a*0x5d58+math.floor(z/65536)
  state[1],state[2],state[3],state[4]=x%65536,y%65536,z%65536,w%65536
end

function Rng.random(range)
  step()
  if range==0 then return state[3]+state[4]*65536 end
  return math.floor((state[4]*range+math.floor(state[3]*range/65536))/65536)
end

return Rng
