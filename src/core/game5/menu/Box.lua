-- The list box that events open in the corner of the field.
local Box={}
local step=14

local function size(g,s)
  local widest=0
  for _,row in ipairs(s.rows) do widest=math.max(widest,g.font:width(row)) end
  local width=8*math.ceil(widest/8)
  return 244-width,8*math.ceil(step*#s.rows/8)+8
end

function Box.draw(g,s)
  local lg=love.graphics
  local x,height=size(g,s)
  local left=x-18
  local about=s.box.about and s.box.about[s.index] or s.title
  require("src.core.game5.View").system(g,g.font:wrap(about,232))
  lg.setColor(0,0,0,0.74)
  lg.rectangle("fill",left,2,254-left,height+2)
  lg.setColor(1,1,1)
  lg.rectangle("fill",left,2,254-left,2)
  lg.rectangle("fill",left,height+2,254-left,2)
  lg.rectangle("fill",left,4,2,height-2)
  lg.rectangle("fill",252,4,2,height-2)
  for i,row in ipairs(s.rows) do g.font:draw(row,x,8+step*(i-1),{color={1,1,1},shadow={0,0,0}}) end
  local y=16+step*(s.index-1)
  lg.setColor(1,1,1)
  lg.polygon("fill",x-9,y-4,x-3,y,x-9,y+4)
end

function Box.at(g,s,x,y)
  local text=size(g,s)
  local i=math.floor((y-8)/step)+1
  return x>=text-16 and s.rows[i] and i or nil
end

return Box
