-- The text printer of Voltorb Flip (render_text.c). It is updated at 60 Hz.
-- A page break waits for a button or a touch and clears the window, a line
-- break of the other kind waits and moves the text up by a line.
local Dialogue=require("src.core.game4.Dialogue")
local Input=require("src.core.Input")
local Sound=require("src.core.game4.field.Sound")
local Words={}
Words.__index=Words
local pattern="[%z\1-\127\194-\244][\128-\191]*"
-- Updates between two letters, by text speed.
local speeds={[0]=7,3,0}

-- owner has the key and the touch of this update.
function Words.new(owner,bank)
  return setmetatable({owner=owner,bank=bank,dialogue=Dialogue.new(owner.cart),lines={"",""},done=true},Words)
end

function Words:text(id,values) return self.dialogue:message(self.bank,id,values,true) or "" end

function Words:say(id,values)
  local chars={}
  for ch in self:text(id,values):gmatch(pattern) do chars[#chars+1]=ch end
  local settings=self.owner.player.settings
  self.chars,self.next,self.lines,self.row=chars,1,{"",""},1
  self.speed,self.delay=speeds[settings and settings[1] or 1] or 3,0
  self.done,self.hurry,self.pause,self.scroll=false,nil,nil,nil
end

function Words:show(id,values) self.lines,self.done={self:text(id,values),""},true end

function Words:finished() return self.done end

local function touching(owner)
  if owner.tap then return true end
  local mouse=require("src.core.ds.Companion").mouse()
  if owner.stylus and not (mouse and mouse.isDown and mouse.isDown(1)) then owner.stylus=nil end
  return owner.stylus
end

function Words:update()
  if self.done then return end
  local owner=self.owner
  local button=owner.key=="z" or owner.key=="x"
  if self.pause then
    if not (button or owner.tap) then return end
    Sound.effect(owner,Sound.select)
    if self.pause=="\r" then self.lines,self.row={"",""},1 else self.scroll=0 end
    self.pause=nil
    return
  end
  if self.scroll then
    if self.scroll<16 then self.scroll=self.scroll+4; return end
    self.lines,self.scroll={self.lines[2],""},nil
    return
  end
  -- Buttons speed the text up once they have been pressed during it.
  if self.hurry and Input.state and (Input:isDown("a") or Input:isDown("b")) or touching(owner) then self.delay=0 end
  if self.delay>0 then
    self.delay=self.delay-1
    if button then self.hurry,self.delay=true,0 end
    return
  end
  self.delay=self.speed
  local ch=self.chars[self.next]
  self.next=self.next+1
  if not ch then self.done=true
  elseif ch=="\n" then self.row=2
  elseif ch=="\r" or ch=="\f" then self.pause,self.since=ch,owner.tick
  else self.lines[self.row]=self.lines[self.row]..ch end
end

return Words
