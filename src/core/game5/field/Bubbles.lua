-- The small balloons of a crowd (overlay 21 +0x29200). Up to eight float
-- over the field, next to the balloon of the speaker.
local Bubbles={}
local ticks=8

-- x and y are in tiles of eight pixels.
function Bubbles.open(g,slot,text,x,y)
  local lines={}
  for line in text:gmatch("[^\n]+") do lines[#lines+1]=line end
  local width=0
  for _,line in ipairs(lines) do width=math.max(width,g.font:width(line)) end
  local w,h=math.ceil((width+2)/8),#lines*2
  if x+w>31 then x=31-w end
  if y+h>24 then y=4 end
  g.field.bubbles=g.field.bubbles or {}
  g.field.bubbles[slot]={lines=lines,x=x*8,y=y*8,w=w*8,h=h*8,at=g.time}
end

function Bubbles.close(g,slot)
  local b=g.field.bubbles and g.field.bubbles[slot]
  if b then b.closed=b.closed or g.time end
end

function Bubbles.any(g)
  for _,b in pairs(g.field.bubbles or {}) do
    if not b.closed then return true end
  end
  return false
end

-- A balloon opens and closes in quarters, two frames each.
function Bubbles.scale(b,time)
  local age=math.floor((time-b.at)*60+1e-6)
  if b.closed then age=math.min(age,ticks-1-math.floor((time-b.closed)*60+1e-6)) end
  return math.max(0,math.min(4,math.ceil(age/2)))/4
end

function Bubbles.draw(g)
  local lg=love.graphics
  for slot,b in pairs(g.field.bubbles or {}) do
    local scale=Bubbles.scale(b,g.time)
    if b.closed and scale==0 then g.field.bubbles[slot]=nil end
    if scale>0 then
      local w,h=b.w*scale,b.h*scale
      lg.push("all")
      lg.setColor(251/255,251/255,251/255)
      lg.rectangle("fill",b.x+(b.w-w)/2-2,b.y+(b.h-h)/2,w+4,h,4,4)
      if scale==1 then
        for i,line in ipairs(b.lines) do g.font:draw(line,b.x+2,b.y+(i-1)*16) end
      end
      lg.pop()
    end
  end
end

return Bubbles
