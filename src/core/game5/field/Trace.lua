-- Overlay 21 0x0218ed9c: the camera takes its height from a ring of seven
-- samples and reads six ticks back.
local Trace={lag=6/30,drain=8}

function Trace.reset(field) field.trace=nil end

-- The camera's height above the player's own.
function Trace.offset(field,p,x,y,height,time)
  local t=field.trace
  local last=t and t[#t]
  if not t or t.player~=p or t.map~=p.map or time<last[1] or time-last[1]>=Trace.lag
    or math.abs(x-t.x)+math.abs(y-t.y)>2 then
    field.trace={player=p,map=p.map,x=x,y=y,{time,height}}
    return 0
  end
  t.x,t.y=x,y
  if time>last[1] then t[#t+1]={time,height} else last[2]=height end
  local want=time-Trace.lag
  while t[2] and t[2][1]<=want do table.remove(t,1) end
  local a,b=t[1],t[2]
  if not b or want<=a[1] then return a[2]-height end
  return a[2]+(b[2]-a[2])*(want-a[1])/(b[1]-a[1])-height
end

return Trace
