-- The list box that events open in the corner of the field.
local Box={}
local step=14
-- The window holds seven rows, and the list turns through six of them.
local shown,page=7,6
local ink,shadow={11/31,10/31,10/31},{20/31,20/31,21/31}
local bright,dim={color={1,1,1},shadow={0.53,0.53,0.53}},{color=ink,shadow=shadow}

local function size(g,s)
  local widest=0
  for _,row in ipairs(s.rows) do widest=math.max(widest,g.font:width(row)) end
  local width=8*math.ceil(widest/8)
  return 245-width,8*math.ceil(step*math.min(shown,#s.rows)/8),8*((s.box.y or 1)-1)
end

-- The dark window of signs and machines, x and y at its white edge.
function Box.dark(x,y,w,h)
  local lg=love.graphics
  lg.setColor(0,0,0,0.79)
  lg.rectangle("fill",x+2,y+4,w-4,h-8)
  lg.setColor(1,1,1)
  lg.rectangle("line",x+0.5,y+0.5,w-1,h-1)
  lg.setColor(0.98,0.98,0.98,0.85)
  lg.rectangle("fill",x+1,y+1,w-2,2)
  lg.rectangle("fill",x+1,y+h-3,w-2,2)
  lg.setColor(0.44,0.44,0.44,0.79)
  lg.rectangle("fill",x+1,y+3,w-2,1)
  lg.rectangle("fill",x+1,y+h-4,w-2,1)
  lg.rectangle("fill",x+1,y+4,1,h-8)
  lg.rectangle("fill",x+w-2,y+4,1,h-8)
  lg.setColor(1,1,1)
end

local function cursor(x,y,style)
  local lg=love.graphics
  lg.setColor(style.shadow)
  lg.rectangle("fill",x,y+6,3,1)
  lg.rectangle("fill",x+3,y+5,2,1)
  lg.rectangle("fill",x+5,y+4,1,1)
  lg.setColor(style.color)
  lg.rectangle("fill",x,y,3,6)
  lg.rectangle("fill",x+3,y+1,2,4)
  lg.rectangle("fill",x+5,y+2,1,2)
  lg.setColor(1,1,1)
end

-- Dark for a machine's window, white beside a speaker's balloon.
function Box.frame(g,x,y,w,h,dark)
  if dark then Box.dark(x+2,y+2,w-4,h-4)
  else require("src.core.game5.View").frame(g,x,y,w,h) end
  return dark and bright or dim
end

function Box.yesNo(g,x,y,rows,index,dark)
  local style=Box.frame(g,x,y,256-x,48,dark)
  for i=1,2 do
    local at=y+11+step*(i-1)
    g.font:draw(rows[i],x+21,at,style)
    if i==index then cursor(x+12,at+3,style) end
  end
end

-- What the player has, while an event keeps it on the screen.
function Box.money(g)
  Box.dark(170,2,84,28)
  g.font:draw(("$%7d"):format(g.player.money),177,8,bright)
end

-- The text of the question, which the box waits for.
function Box.printing(g) return g.printTime~=nil and g.printTime*g.printRate<g.pageLength end

function Box.printAll(g)
  g.printTime=g.pageLength/g.printRate+0.01
  g.pageAt,g.scrollFrom=nil,nil
end

function Box.first(s) return s.top or 1 end

local function move(s,down)
  local top,n=Box.first(s),#s.rows
  local at=s.index-top+1
  if down and s.index<n then
    s.index=s.index+1
    if at>=4 and top+page<=n then top=top+1 end
  elseif not down and s.index>1 then
    s.index=s.index-1
    if at<=3 and top>1 then top=top-1 end
  end
  s.top=top
end

function Box.open(s)
  local index=s.index
  s.index,s.top=1,1
  for _=2,index do move(s,true) end
end

function Box.press(g,s,key)
  if key=="up" or key=="down" then
    if s.wrap and (key=="up" and s.index==1 or key=="down" and s.index==#s.rows) then
      s.index=key=="up" and #s.rows or 1
      return Box.open(s)
    end
    move(s,key=="down")
  elseif (key=="left" or key=="right") and s.pageJump~=false then
    for _=1,page do move(s,key=="right") end
  end
end

function Box.draw(g,s)
  local View=require("src.core.game5.View")
  local x,height,y=size(g,s)
  local dark=not s.box.speech
  local about=s.box.about and s.box.about[s.index]
  if about then View.system(g,g.font:wrap(about,232))
  elseif s.box.prompt then
    if View.prompt(g) then return end
  elseif s.title~="" then View.system(g,g.font:wrap(s.title,232)) end
  local style=Box.frame(g,x-21,y,277-x,height+16,dark)
  local top=Box.first(s)
  for i=top,math.min(#s.rows,top+shown-1) do
    g.font:draw(s.rows[i],x,y+8+step*(i-top),style)
  end
  cursor(x-10,y+11+step*(s.index-top),style)
end

function Box.at(g,s,x,y)
  local text,_,top=size(g,s)
  local row=math.floor((y-top-8)/step)
  local i=row+Box.first(s)
  return x>=text-16 and row>=0 and row<shown and s.rows[i] and i or nil
end

return Box
