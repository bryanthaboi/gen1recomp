-- Signing the Trainer Card (overlay_trainer_card_signature.c, a/0/9/1). What
-- was written is kept in p.signature, a bit for each of 192x64 dots: 48 hex
-- digits per row, with the leftmost dot in the lowest bit.
local Art=require("src.core.game4.UiArt")
local Input=require("src.core.Input")
local Records=require("src.core.game4.Records")
local Screen=require("src.core.game4.mail.Screen")
local Ui=require("src.core.game4.dressup.Ui")
local Signature=Screen.class()
local g=love and love.graphics
local path,bank="a/0/9/1",252
local width,height,left,top=192,64,32,72
local pen=1689
local floor,abs,min,max=math.floor,math.abs,math.min,math.max
local inside=Screen.inside

function Signature.valid(v) return type(v)=="string" and #v==width*height/4 and not v:find("[^0-9a-f]") end
function Signature.exists(p) return Signature.valid(p.signature) and p.signature:find("[^0]")~=nil end

function Signature.pack(dots)
  local rows={}
  for y=0,height-1 do
    for x=0,width-1,4 do
      local digit=0
      for bit=0,3 do if dots[y*width+x+bit] then digit=digit+2^bit end end
      rows[#rows+1]=("%x"):format(digit)
    end
  end
  return table.concat(rows)
end
function Signature.unpack(v)
  local dots={}
  for i=1,#v do
    local digit=tonumber(v:sub(i,i),16)
    for bit=0,3 do if floor(digit/2^bit)%2==1 then dots[4*i-4+bit]=true end end
  end
  return dots
end

-- ------- the pen

-- It leaves two dots by two, one to the right of and below its tip.
local function dot(self,x,y)
  for dy=1,2 do for dx=1,2 do
    local px,py=x+dx,y+dy
    if px>=0 and px<width and py>=0 and py<height and not self.dots[py*width+px] then
      self.dots[py*width+px]=true
      self.wet[#self.wet+1]={px,py}
    end
  end end
end
local function line(self,x0,y0,x1,y1)
  local dx,dy=abs(x1-x0),abs(y1-y0)
  local steep=dx<=dy
  -- It always goes to the right, or down if it is steep.
  if steep and y0>y1 or not steep and x0>x1 then x0,y0,x1,y1=x1,y1,x0,y0 end
  local long,short=steep and dy or dx,steep and dx or dy
  local by=steep and (x0<x1 and 1 or -1) or (y0<y1 and 1 or -1)
  local err=floor(long/2)
  dot(self,x0,y0)
  for _=1,long do
    err=err-short
    local turn=err<0
    if turn then err=err+long end
    if steep then x0,y0=x0+(turn and by or 0),y0+1 else x0,y0=x0+1,y0+(turn and by or 0) end
    dot(self,x0,y0)
  end
end

-- UpdatePenSound: a scratch when the pen sets off, and each time it turns.
local function scratch(self,x,y)
  local last=self.last
  self.last={x,y}
  if not last then return end
  local dx,dy=x-last[1],y-last[2]
  if max(abs(dx),abs(dy))<3 or max(abs(dx),abs(dy))>40 then return end
  dx,dy=dx<0 and -1 or 1,dy<0 and -1 or 1
  local was=self.way
  if (not was or was[1]*dx<0 or was[2]*dy<0) and not self:scratching() then self:effect(pen) end
  self.way={dx,dy}
end
function Signature:scratching()
  local audio=self.audio
  return audio~=nil and audio.effectPlaying~=nil and audio:effectPlaying(pen)==true
end

-- The original is only for the stylus. For a pad there is a hand: the arrows
-- move it, and it writes as long as A is held.
local directions={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local function moveHand(self)
  local hand=self.hand
  if self.touch then
    self.hand=nil
    return
  end
  for name,d in pairs(directions) do
    local ticks=self.held[name] or 0
    if ticks>0 or self.key==name then
      if not hand then
        hand={x=left+16,y=top+height/2}
        self.hand=hand
        return
      end
      -- Slowly at first, so that letters can be formed.
      local step=(self.key==name or ticks>24) and 2 or 1
      hand.x,hand.y=min(251,max(2,hand.x+step*d[1])),min(189,max(2,hand.y+step*d[2]))
    end
  end
  if hand then hand.down=Input:isDown("a") or self.key=="z" end
end
local function tip(self)
  if self.touch then return floor(self.touch.x),floor(self.touch.y) end
  local hand=self.hand
  if hand then
    if hand.down then return hand.x,hand.y end
    return
  end
  local x,y=self:touching()
  if x then return floor(x),floor(y) end
end

-- Writes until DONE is touched, or B or Start pressed.
local function write(self)
  while true do
    coroutine.yield()
    moveHand(self)
    local x,y=tip(self)
    local tapped=self.touch or self.key=="z" and self.hand
    if tapped and inside({x=x or 0,y=y or 0},203,166,53,26) or self.key=="x" or self.key=="escape" then
      self.from,self.last=nil,nil
      return
    end
    if x then
      if inside({x=x,y=y},left,top,width,height) then scratch(self,x,y) end
      local from=not self.touch and self.from or {x,y}
      line(self,from[1]-left,from[2]-top,x-left,y-top)
      self.from={x,y}
    else self.from,self.last=nil,nil end
  end
end

function Signature:run()
  local function ask(id)
    self:type(self.text:message(bank,id))
    self.bare=true
    local yes=self:ask(200,48)
    self.message=nil
    return yes
  end
  self:fade(false,16)
  self.started=self.tick
  while true do
    write(self)
    self.pressed=self.tick
    self:effect(Screen.decide)
    if ask(10) then break end
    self.pressed=nil
    if ask(11) then self.dots,self.wet,self.image={},{},nil end
    self.bare=nil
  end
  Records.score(self.player,4)
  Records.add(self.player,115)
  self.player.signature=Signature.pack(self.dots)
  self:fade(true,16)
end

-- It starts with an empty card, whatever was written on it before.
function Signature.open(game,done) return Screen.open(Signature,game,{dots={},wet={}},done) end

-- ------- drawing

local function picture(dots)
  local data=love.image.newImageData(width,height)
  for at in pairs(dots) do data:setPixel(at%width,floor(at/width),1,1,1,1) end
  local image=g.newImage(data)
  image:setFilter("nearest","nearest")
  return image,data
end

-- What is on the card of this player.
function Signature.stamp(screen,x,y,color)
  local p=screen.player
  if not Signature.exists(p) then return end
  if screen.signedAs~=p.signature then
    local image,data=picture(Signature.unpack(p.signature))
    data:release()
    screen.signedAs,screen.signed=p.signature,image
  end
  g.setColor(color)
  g.draw(screen.signed,x,y)
  g.setColor(1,1,1)
end

-- DONE has an edge in color 12, whose green swells and fades (AnimateButtonPalette).
function Signature.green(ticks)
  local swing=math.sin(math.rad(20*(ticks%19)))*10
  return 15+(swing<0 and math.ceil(swing) or floor(swing))
end
local function done(self)
  local green=Signature.green(self.started and floor((self.tick-self.started)/2) or 0)
  self.done=self.done or {}
  if not self.done[green] then
    -- Its place in the file, after two headers of 16 and 24 bytes.
    local colors,at=Art.member(self.cart,path,1),40+2*12
    local value=green*32+29
    colors=colors:sub(1,at)..string.char(value%256,floor(value/256))..colors:sub(at+3)
    self.done[green]={path=path,tiles=7,cells=8,anims=9,colors=colors,palette=0}
  end
  return self.done[green]
end
function Signature:drawLower()
  g.draw(self:picture("lower",Art.screen,path,3,5,0,{opaque=true}))
  local colors,ink=self:colors(path,0),self:colors("a/0/1/6",8)
  local title=self.text:message(bank,9)
  self:font(1):draw(title,16+floor((224-self:font(1):width(title))/2),16,{color=ink[1],shadow=ink[2]})
  g.setColor(colors[18])
  g.rectangle("fill",left,top,width,height)
  if not self.image then self.image,self.data=picture(self.dots)
  elseif self.wet[1] then
    for _,at in ipairs(self.wet) do self.data:setPixel(at[1],at[2],1,1,1,1) end
    self.image:replacePixels(self.data)
  end
  self.wet={}
  g.setColor(colors[17])
  g.draw(self.image,left,top)
  g.setColor(1,1,1)
  if not self.bare then
    self:sprite(done(self),self.pressed and 1 or 0,224,175,self.tick-(self.pressed or 0))
    local font,word=self:font(2),self.text:message(bank,12)
    local face=self:colors(path,1)
    -- The word is two pictures of 32x16 in the button, 28 left of its middle.
    local x,y=196+floor((64-font:width(word))/2),171
    self.edges=self.edges or Ui.outline(font,word)
    g.setColor(face[2])
    g.draw(self.edges,x,y)
    g.setColor(1,1,1)
    font:draw(word,x,y,{color=face[14],shadow=face[7]})
  end
  if self.hand and not self.prompt and not self.message then Ui.hand(self,self.hand) end
  g.push()
  g.translate(0,-144)
  self:drawMessage(4)
  g.pop()
  self:drawPrompt()
end

function Signature:drawUpper() g.draw(self:picture("upper",Art.screen,path,4,6,2,{opaque=true})) end

return Signature
