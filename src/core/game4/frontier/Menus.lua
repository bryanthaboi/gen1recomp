-- The message window, the menus and the YES/NO box of the Frontier's rooms
-- (frontier_script_ui.c). All of it is on the upper screen. update takes the
-- buttons of one frame: a, b, up, down, left, right, held and touch, which is
-- {x,y} in DS pixels of that screen, or true for one on the lower screen.
local Input = require("src.core.Input")
local Sound = require("src.core.game4.field.Sound")
local Menus = {std=191,waiting=0xEEEE,cancel=0xFFFE,close=0xEEDD}
local floor, max, min = math.floor, math.max, math.min

local function held(name) return Input.state and Input:isDown(name) end

-- ------- a message

local Text={}
Text.__index=Text

-- \r starts a clean page and \f moves up by a line. Both wait for a button.
-- One at the end of the text does so too.
local function split(font,text)
  local parts,lines={},{}
  local body,tail=text:match("^(.-)([\r\n\f]*)$")
  for line,control in (body.."\n"):gmatch("([^\r\n\f]*)([\r\n\f])") do
    for _,piece in ipairs(font and font:wrap(line,216) or {line}) do
      if #lines==2 then table.remove(lines,1) end
      lines[#lines+1]=piece
    end
    if control~="\n" then
      parts[#parts+1]={lines=lines,control=control}
      lines=control=="\f" and {lines[#lines]} or {}
    end
  end
  parts[#parts+1]={lines=lines,control=tail:match("[\r\f]")}
  return parts
end

-- how: speed 0 to 2 as in the options or "now", quick if the buttons A and B
-- speed it up.
function Menus.message(screen,text,how)
  how=how or {}
  local self=setmetatable({screen=screen,frame=how.frame or 0,quick=how.quick,time=0,part=1,
    speed=how.speed=="now" and "now" or ({[0]=.25,.5,2})[how.speed or 1] or .5},Text)
  self.parts=split(screen.font,text)
  self.text=text
  self:open()
  return self
end

function Text:open()
  local part=self.parts[self.part]
  self.line=table.concat(part.lines,"\n")
  self.count=self.part>1 and self.parts[self.part-1].control=="\f" and #part.lines[1]+1 or 0
  self.waiting,self.fast=nil,nil
  if self.speed=="now" then self.count=#self.line end
end

function Text:update(keys)
  if self.done then return end
  self.time=self.time+1
  if self.waiting then
    if keys.a or keys.b or keys.touch then
      Sound.effect(self.screen,Sound.select)
      if self.part==#self.parts then self.done,self.waiting=true,nil return end
      self.part=self.part+1
      self:open()
    end
    return
  end
  if self.speed~="now" then
    if self.quick and (keys.a or keys.b) or keys.touch then self.fast=true end
    local fast=self.fast or self.quick and (held("a") or held("b"))
    self.count=self.count+(fast and 2 or self.speed)
  end
  if self.count<#self.line then return end
  if self.parts[self.part].control then self.waiting,self.arrow=true,self.time
  else self.done=true end
end

function Text:draw(hud)
  local count=min(#self.line,floor(self.count))
  -- Cut only between characters.
  while count>0 and count<#self.line do
    local byte=self.line:byte(count+1)
    if byte<128 or byte>=192 then break end
    count=count-1
  end
  hud:message(self.line:sub(1,count),self.frame)
  if self.waiting then hud:arrow((self.time-self.arrow)/30,self.frame) end
end

-- ------- a menu

local Menu={}
Menu.__index=Menu

-- how: x, y in tiles, first (the chosen row from 0), cancel, list for the
-- kind with eight rows at most, say(id) for a description in the message window.
function Menus.menu(screen,how)
  return setmetatable({screen=screen,x=how.x,y=how.y,cursor=how.first or 0,top=0,cancels=how.cancel,
    list=how.list,say=how.say,items={},delay=3},Menu)
end
function Menu:add(text,value,hint)
  self.items[#self.items+1]={text=text,hint=hint~=0xFF and hint or nil,
    value=not (self.list and value==0xFA) and value or nil}
end

function Menu:show()
  local font,wide=self.screen.regular,0
  for _,item in ipairs(self.items) do wide=max(wide,font and font:width(item.text) or 0) end
  self.wide=math.ceil((wide+12)/8)
  self.rows=self.list and min(8,#self.items) or #self.items
  self.x=self.x-(self.right and self.wide or 0)
  self.y=self.y-(self.bottom and self.rows*2 or 0)
  self.shown=true
  self:hint()
end

function Menu:hint()
  local item=self.items[self.cursor+1]
  if item and item.hint and self.say then self.say(item.hint) end
end

local function step(self,by)
  local count=#self.items
  local at=self.cursor
  repeat
    at=at+by
    if at<0 or at>=count then
      if self.list or count<4 then return end
      at=at%count
    end
  until self.items[at+1].value
  self.cursor=at
  if at<self.top then self.top=at elseif at>=self.top+self.rows then self.top=at-self.rows+1 end
  Sound.effect(self.screen,Sound.select)
end

-- Answers with the choice once there is one.
function Menu:update(keys)
  if not self.shown or self.result then return self.result end
  if self.delay>0 then self.delay=self.delay-1 return end
  if self.busy and self.busy() then return end
  local chosen
  if keys.up then step(self,-1)
  elseif keys.down then step(self,1)
  elseif self.list and keys.left then for _=1,self.rows do step(self,-1) end
  elseif self.list and keys.right then for _=1,self.rows do step(self,1) end end
  if keys.up or keys.down or keys.left or keys.right then self:hint() end
  local touch=keys.touch
  if type(touch)=="table" and touch[1]>=self.x*8-4 and touch[1]<(self.x+self.wide)*8+4 then
    local row=floor((touch[2]-self.y*8)/16)
    if row>=0 and row<self.rows and self.items[self.top+row+1].value then
      self.cursor=self.top+row
      self:hint()
    end
  end
  if keys.a or type(touch)=="table" then chosen=self.items[self.cursor+1].value
  elseif keys.b and self.cancels then chosen=Menus.cancel end
  if chosen then
    Sound.effect(self.screen,Sound.select)
    self.result=chosen
  end
  return chosen
end

local head={color={222/255,49/255,33/255},shadow={1,173/255,189/255}}
function Menu:draw(hud)
  if not self.shown then return end
  local x,y=self.x*8,self.y*8
  hud:window(x,y,self.wide*8,self.rows*16)
  for row=0,self.rows-1 do
    local item=self.items[self.top+row+1]
    if self.top+row==self.cursor then hud.regular:draw("‣",x+(self.list and 2 or 0),y+row*16) end
    if item.value then hud.regular:draw(item.text,x+12,y+row*16)
    else hud.regular:draw(item.text,x+1,y+row*16,head) end
  end
end

-- ------- YES and NO

local Ask={}
Ask.__index=Ask
function Menus.ask(screen,first,yes,no)
  return setmetatable({screen=screen,cursor=first or 0,text={yes,no}},Ask)
end
-- 0 is yes and 1 is no.
function Ask:update(keys)
  if self.result then return self.result end
  local to=keys.up and 0 or keys.down and 1
  if to and to~=self.cursor then
    self.cursor=to
    Sound.effect(self.screen,Sound.select)
  end
  local touch=keys.touch
  if type(touch)=="table" and touch[1]>=196 and touch[2]>=104 and touch[2]<136 then
    self.cursor=touch[2]>=120 and 1 or 0
  end
  if keys.a or type(touch)=="table" then self.result=self.cursor
  elseif keys.b then self.result=1 end
  if self.result then Sound.effect(self.screen,Sound.select) end
  return self.result
end
function Ask:draw(hud)
  hud:window(200,104,48,32)
  for i=0,1 do
    if i==self.cursor then hud.regular:draw("‣",200,104+i*16) end
    hud.regular:draw(self.text[i+1],208,104+i*16)
  end
end

return Menus
