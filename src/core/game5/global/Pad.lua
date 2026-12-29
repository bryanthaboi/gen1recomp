-- The number of a Battle Video: 12 digits, 2, 5 and 5 of them together.
local Pad={}
local total=12
local EXIT,OK=11,12

local function place(i)
  if i>10 then return i==EXIT and 8 or 136,152,112 end
  return 8+48*((i-1)%5),72+32*math.floor((i-1)/5),40
end

local function push(g,i)
  local s=g.service
  if i==EXIT then return g:resume() end
  if i==OK then
    if #s.digits==total then return g:resume(s.digits) end
  elseif #s.digits<total then
    s.digits=s.digits..(i-1)
    if #s.digits==total then s.at=OK end
  end
end

function Pad.press(g,key)
  local s=g.service
  if key=="a" then return push(g,s.at) end
  if key=="start" then return push(g,OK) end
  if key=="b" then
    if s.digits=="" then return g:resume() end
    s.digits=s.digits:sub(1,-2)
  elseif s.at>10 then
    if key=="left" or key=="right" then s.at=s.at==EXIT and OK or EXIT
    else s.at=(key=="up" and 5 or 0)+(s.at==EXIT and 2 or 4) end
  else
    local column,row=(s.at-1)%5,math.floor((s.at-1)/5)
    if key=="left" then column=(column+4)%5 elseif key=="right" then column=(column+1)%5
    else row=row+(key=="up" and -1 or key=="down" and 1 or 0) end
    s.at=(row<0 or row>1) and (column<3 and EXIT or OK) or row*5+column+1
  end
end

function Pad.tap(g,x,y)
  for i=1,OK do
    local left,top,width=place(i)
    if x>=left and x<left+width and y>=top and y<top+24 then
      g.service.at=i
      return push(g,i)
    end
  end
end

function Pad.draw(g)
  local ui,s=g.options,g.service
  ui:drawHeader(s.title)
  local x=36
  for i=1,total do
    g.font:draw(s.digits:sub(i,i)~="" and s.digits:sub(i,i) or "_",x,36,ui.ink[i==#s.digits+1 and 7 or 0])
    x=x+13
    if i==2 or i==7 then
      g.font:draw("-",x,36,ui.ink[0])
      x=x+13
    end
  end
  for i=1,OK do
    local left,top,width=place(i)
    ui.buttons:draw(i==EXIT and s.exit or i==OK and s.ok or tostring(i-1),left,top,width,s.at==i)
  end
end

function Pad.release() end

-- Answers the digits, or nothing.
function Pad.open(g,title,exit,ok)
  return require("src.core.game5.menu.Services").open(g,Pad,{title=title,exit=exit,ok=ok,digits="",at=1})
end

return Pad
