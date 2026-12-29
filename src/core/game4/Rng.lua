-- src/math_util.c:62
local Rng = {}
local state

function Rng.seed(seed) state = seed % 4294967296 end
function Rng.state() return state end

function Rng.next()
  if not state then Rng.seed(math.random(0,65535)*65536+math.random(0,65535)) end
  local low,high = state%65536,math.floor(state/65536)
  state = (low*1103515245+high*1103515245%65536*65536+24691)%4294967296
  return math.floor(state/65536)
end

function Rng.random(low,high)
  if not low then return Rng.next()/65536 end
  if not high then low,high = 1,low end
  local range = high-low+1
  if range<1 then return low end
  if range>65536 then return low+(Rng.next()+Rng.next()*65536)%range end
  return low+Rng.next()%range
end

return Rng
