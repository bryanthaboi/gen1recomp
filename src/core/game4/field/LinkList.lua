-- The two lists of the wireless club: whose group to join, and who has come to
-- the player's own. From communication_club.c and comm_club_buttons.c. Nobody
-- is ever nearby, so the rows stay empty until the player quits.
local Art=require("src.core.game4.UiArt")
local Font=require("src.core.game4.Font")
local Movement=require("src.core.game4.field.Movement")
local Sound=require("src.core.game4.field.Sound")
local Widgets=require("src.core.game4.battle.Widgets")
local LinkList={}
LinkList.__index=LinkList
local rows,shown=16,5

-- By COMM_TYPE: the message of a guest and of a host, bank 182.
local words={[1]={49,8},[2]={50,9},[3]={52,11},[4]={51,10},[5]={51,10},[6]={56,15},[7]={57,16},
  [16]={59,18},[27]={60,19},[28]={61,20},[30]={62,21},[31]={63,22},[32]={64,23},
  [37]={53,12},[38]={53,12},[39]={54,13}}
-- The fewest and the most players of a group, where it isn't two.
local players={[4]={4,4},[5]={4,4},[6]={2,4},[7]={2,5},[8]={2,4},[39]={2,5},[40]={2,4}}

-- course is the Pokéathlon's. done(1) is called when the player quits.
function LinkList.new(game,hosting,kind,course,done)
  local message=words[kind]
  message=message and message[hosting and 2 or 1]
  -- Type 8 has a message for each course as well, but they are all blank.
  if kind==8 then message=course+(hosting and 117 or 122)
  elseif kind==40 then message=course+(hosting and 142 or 148) end
  local count=players[kind] or {2,2}
  local text=message and game.dialogue:message(182,message,nil,true) or ""
  return setmetatable({game=game,hosting=hosting,done=done,text=text:gsub("[\r\n\f]+$",""),shown=0,
    need=count[1]-1,more=count[2]>2,scroll=0,row=1,overField=true},LinkList)
end

function LinkList:ready() return self.done and self.shown>=#self.text end

-- The two buttons, or the only one a host of two has.
function LinkList:choices()
  if not self.hosting then return {333,334} end
  return self.more and {336,334} or {334}
end

local function quit(self)
  self.game:effect(Sound.select)
  local done=self.done
  self.done=nil
  done(1)
end

local function press(self,message)
  if message==334 then return quit(self) end
  -- A group that is too small can't start, and an empty row can't be joined.
  if message==333 then self.game:effect(Sound.select) end
end

-- ListMenu: the arrow stops in the middle and the rows go on under it.
local function step(self,down)
  local last=rows-shown
  if down then
    if self.row<(self.scroll==last and shown or 4) then self.row=self.row+1
    elseif self.scroll<last then self.scroll=self.scroll+1
    else return end
  elseif self.row>(self.scroll==0 and 1 or 2) then self.row=self.row-1
  elseif self.scroll>0 then self.scroll=self.scroll-1
  else return end
  return true
end

function LinkList:keypressed(key)
  if not self:ready() then return end
  if key=="x" then return quit(self) end
  if key=="z" then return press(self,self:choices()[1]) end
  if self.hosting then return end
  local moved
  for _=1,(key=="left" or key=="right") and shown or 1 do
    if key=="up" or key=="left" then moved=step(self,false) or moved
    elseif key=="down" or key=="right" then moved=step(self,true) or moved end
  end
  if moved then self.game:effect(Sound.select) end
end

-- One screen has no room for the big buttons. A small window takes their place.
local small={left=168,width=80}
local function smallChoices(self) return self.hosting and {24} or {14,24} end

function LinkList:mousepressed(x,y)
  if not self:ready() then return end
  x,y=x/2,y/2
  if self.game.dualScreen then
    local list=self:choices()
    for i,message in ipairs(list) do
      local top=list[2] and 40+56*(i-1) or 80
      if y>=top and y<top+48 then
        self.pressed,self.flash=i,4/Movement.rate
        return press(self,message)
      end
    end
    return
  end
  local list=smallChoices(self)
  local top=136-16*#list
  if x>=small.left and y>=top and y<136 then
    return press(self,list[math.floor((y-top)/16)+1]==24 and 334 or 333)
  end
  local row=math.floor((y-16)/16)+1
  if not self.hosting and x>=8 and x<168 and row>=1 and row<=shown then
    self.row=row
    self.game:effect(Sound.select)
  end
end

function LinkList:update(dt)
  if self.flash then self.flash=self.flash>dt and self.flash-dt or nil end
  if self.shown<#self.text then
    local Input=require("src.core.Input")
    local speed=require("src.core.game4.TextSpeed")(self.game.player.settings)
    self.shown=self.shown+dt*(Input:isDown("b") and 180 or speed)
  end
end

-- ------- drawing

local function buttons(self)
  local g,cart=love.graphics,self.game.cart
  if not self.base then
    self.base=Art.screen(cart,"a/2/3/7",1,9,0,{opaque=true})
    self.plates={Art.screen(cart,"a/2/3/7",1,10,0),Art.screen(cart,"a/2/3/7",1,10,0,{bank=-1})}
    self.strip=g.newQuad(0,48,256,48,256,192)
    self.bold=Font.new(cart,4)
    local colors=Widgets.colors(cart,"a/2/3/7",0)
    self.ink={color=colors[66],shadow=colors[65],align="center"} -- palette 4
  end
  g.setColor(1,1,1)
  g.draw(self.base)
  if not self:ready() then return end
  local list=self:choices()
  for i,message in ipairs(list) do
    local top=list[2] and 40+56*(i-1) or 80
    g.setColor(1,1,1)
    g.draw(self.plates[self.flash and self.pressed==i and 2 or 1],self.strip,0,top)
    self.bold:draw(self.game.dialogue:message(191,message,nil,true),128,top+16,self.ink)
  end
end

local function windows(self)
  local game,hud=self.game,self.game.hud
  local p,font,text=game.player,hud.regular,game.dialogue
  local id=("%05d"):format((p.trainerId or 0)%65536)
  if self.hosting then
    hud:window(176,16,72,32)
    font:draw(text:message(182,80,{tostring(self.need)},true),178,18)
  else
    hud:window(184,16,64,32)
    font:draw(text:message(182,75,{p.name,id},true),186,18)
  end
  if self:ready() then
    if self.hosting then
      hud:window(8,16,136,96)
      font:draw(p.name,16,16)
      font:draw(text:message(182,78,{"","",id},true),80,16)
    else
      hud:window(8,16,160,80)
      for i=1,shown do
        font:draw(text:message(182,77,{("%02d"):format(self.scroll+i)},true),16,16*i)
      end
      font:draw("‣",8,16*self.row)
    end
  end
  hud.frameId=p.settings and p.settings[6] or 0
  local count=math.min(#self.text,math.floor(self.shown))
  while count>0 and (self.text:byte(count+1) or 0)>=128 and self.text:byte(count+1)<192 do count=count-1 end
  hud:message(self.text:sub(1,count))
end

function LinkList:draw()
  local game=self.game
  if game.dualScreen then
    buttons(self)
    game:screen(1)
    return windows(self)
  end
  windows(self)
  if not self:ready() then return end
  local list,hud=smallChoices(self),game.hud
  hud:window(small.left,136-16*#list,small.width,16*#list)
  for i,message in ipairs(list) do
    hud.regular:draw(game.dialogue:message(191,message,nil,true),small.left+8,120+16*(i-#list))
  end
end

return LinkList
