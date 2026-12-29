-- The commentator's box: two lines at the lower edge of the upper screen, in
-- the player's own frame and at their text speed. A message stops where the
-- original does and goes on with A, B or a touch.
local g=love and love.graphics
local Data=require("src.core.game4.pokeathlon.Data")
local Box={}
Box.__index=Box
local TextSpeed=require("src.core.game4.TextSpeed")
local pattern="[%z\1-\127\194-\244][\128-\191]*"

function Box.new(ui) return setmetatable({ui=ui,screen="top",age=0},Box) end

-- A message with nothing to press at its end stays, and the box is free again
-- as soon as it is written.
function Box:print(text,layout)
  self.parts,self.at,self.shown={},1,0
  local line=1
  for part,mark in (text.."\0"):gmatch("([^\r\f%z]*)([\r\f%z])") do
    if part~="" or #self.parts==0 then
      self.parts[#self.parts+1]={text=part,stop=mark~="\0",scroll=mark=="\f",line=line}
    end
    line=line+1+select(2,part:gsub("\n",""))
  end
  self.layout,self.line=layout or {},1
  self.text=self.parts[1].text
end
function Box:message(bank,number,args) self:print(self.ui:text(bank,number,args),Data.layout(self.ui.cart,bank,number)) end
function Box:close() self.parts,self.text=nil,nil end

local function letters(text) return select(2,text:gsub(pattern,"")) end

function Box:tick()
  if not self.text then return end
  self.age=self.age+1
  local total=letters(self.text)
  if self.shown<total then
    local settings=self.ui.player.settings or {}
    local fast=self.ui:down("x") or self.ui:down("z")
    self.shown=math.min(total,self.shown+(fast and 6 or TextSpeed(settings)/30))
    self.waited=0
  end
end
-- Whether somebody still has to read or press something.
function Box:busy()
  if not self.text then return false end
  return self.shown<letters(self.text) or self.parts[self.at].stop
end
function Box:waiting() return self.text and self.shown>=letters(self.text) and self.parts[self.at].stop end

-- True if the box had a use for the button.
function Box:key(key)
  if not self.text or key~="z" and key~="x" and key~="touch" then return false end
  if self.shown<letters(self.text) then self.shown=letters(self.text);return true end
  local part=self.parts[self.at]
  if not part.stop then return false end
  self.ui:effect(1508)
  local next=self.parts[self.at+1]
  if not next then part.stop=false;return true end
  self.at=self.at+1
  local last=self.text:match("([^\n]*)$")
  self.text=part.scroll and last.."\n"..next.text or next.text
  self.shown=part.scroll and letters(last)+1 or 0
  self.line=part.scroll and next.line-1 or next.line
  return true
end

function Box:draw()
  if not self.text then return end
  local ui=self.ui
  local hud,frame=ui.game.hud,(ui.player.settings or {})[6] or 0
  g.setColor(1,1,1)
  g.rectangle("fill",16,152,216,32)
  hud:frame(frame)()
  local n,out=0,{}
  for ch in self.text:gmatch(pattern) do
    n=n+1
    if n>self.shown then break end
    out[#out+1]=ch
  end
  -- A line in the middle keeps its place while it is being written.
  local ink,shown,row={color=ui.ink[1],shadow=ui.ink[2]},table.concat(out).."\n",0
  local whole=self.text:gmatch("[^\n]*")
  for line in shown:gmatch("([^\n]*)\n") do
    local how=self.layout[self.line+row]
    local full=whole()
    local left=how and how.center and math.max(0,math.floor((216-ui.speech:width(full or line))/2)) or 0
    ui.place(ui.speech,line,how and how.tall and {tall=true},16+left,152+16*row,216,ink)
    row=row+1
  end
  if self:waiting() then hud:arrow(self.age/30,frame) end
end

return Box
