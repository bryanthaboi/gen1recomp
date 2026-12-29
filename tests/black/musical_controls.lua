-- Touch gestures and on-screen Appeal hearts for the Musical Theater tests.
local function drag(x,y,u,v)
  for i=-6,45 do
    local t=math.max(0,math.min(24,i))/24
    T(0,0,x+(u-x)*t,y+(v-y)*t)
  end
  F(44)
end
local function hearts()
  local function isHeart(x)
    local total=0
    for y=134,184 do
      for i=x,x+58 do
        local p=(y*256+i)*4
        if core.bottom[p]>218 and core.bottom[p+1]>135 and core.bottom[p+2]>135 then
          total=total+1
        end
      end
    end
    return total>650
  end
  return (isHeart(2) and 1 or 0)+(isHeart(194) and 2 or 0)
end

return {drag=drag,hearts=hearts}
