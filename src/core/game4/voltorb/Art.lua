-- What Voltorb Flip looks like. The layers are those of the original, from
-- back to front: the table and its cards, the buttons, their names, the
-- numbers and marks, a card's burst, the shade, and the text.
local Animation=require("src.import.gen5.Animation")
local Ui=require("src.core.game4.UiArt")
local Font=require("src.core.game4.Font")
local Widgets=require("src.core.game4.battle.Widgets")
local Art={}
Art.__index=Art
local g=love and love.graphics
local floor=math.floor
local path,fonts,frames,buttons,answers="a/2/6/4","a/0/1/6","a/0/3/8","a/1/6/5","a/1/5/2"
local upper={coins=6,hint=7,how=8,marks=9}
-- The marks of a card and the buttons that set them: which sprite is off, and
-- which is on.
local toggles={[0]={12,8},{15,11},{14,10},{13,9}}

function Art.new(panel)
  local cart=panel.cart
  local self=setmetatable({cart=cart,moves=panel.moves,cells={},pictures={},quads={},small=Font.new(cart),
    text=Font.new(cart,1),bold=Font.new(cart,4)},Art)
  self.ground,self.sky=Widgets.colors(cart,path,0)[0],Widgets.colors(cart,path,1)[0]
  self.board=Ui.screen(cart,path,2,4,0)
  -- The cards cover the table with their first color too. The digits don't.
  self.cards=Ui.tiles(cart,path,2,0,32,8,{opaque=true})
  self.marks=Ui.tiles(cart,path,2,0,32,8)
  self.digits=Ui.tiles(cart,path,3,1,32,9,{opaque=true})
  self.list=Ui.tiles(cart,buttons,1,0,3,9)
  self.listInk=Widgets.colors(cart,buttons,0)
  local plain,words,label=Widgets.colors(cart,fonts,7),Widgets.colors(cart,fonts,8),Widgets.colors(cart,fonts,9)
  self.paper=words[15]
  self.ink={color=words[1],shadow=words[2]}
  self.white={color=plain[15],shadow=plain[1]}
  self.dark={color=plain[1],shadow=plain[2],align="center"}
  self.pale={color=plain[15],shadow=plain[1],align="center"}
  self.label={color=label[1],shadow=label[2],align="center"}
  return self
end

-- A block of tiles from a sheet of w by h tiles.
local function block(self,sheet,tile,w,h,x,y)
  local columns=sheet:getWidth()/8
  local key=columns*2^20+tile*2^10+w*32+h
  local quad=self.quads[key]
  if not quad then
    quad=g.newQuad(tile%columns*8,floor(tile/columns)*8,w*8,h*8,sheet:getDimensions())
    self.quads[key]=quad
  end
  g.draw(sheet,quad,x,y)
end

local function sprite(self,id,tick,x,y,palette)
  local frame=Animation.frame(self.moves,id,tick)
  local key=frame.cell_id*32+(palette or 31)
  self.cells[key]=self.cells[key] or Ui.cell(self.cart,path,11,12,frame.cell_id,10,palette)
  self.cells[key](x+frame.translate_x,y+frame.translate_y)
end

local function cover(alpha)
  g.setColor(0,0,0,alpha)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end
local function fill(c,x,y,w,h)
  g.setColor(c)
  g.rectangle("fill",x,y,w,h)
  g.setColor(1,1,1)
end

local function digits(self,number,y)
  local text=("%05d"):format(number)
  for i=1,5 do block(self,self.digits,0xA0+2*tonumber(text:sub(i,i)),2,4,152+16*i,y) end
end

function Art:upper(panel)
  local words=panel.words
  local id=upper[panel.view]
  self.pictures[id]=self.pictures[id] or Ui.screen(self.cart,path,3,id,1,{opaque=true})
  g.setColor(1,1,1)
  g.draw(self.pictures[id])
  local function middle(message,x,y,w,values)
    self.small:draw(words:text(message,values),x+w/2,y,self.dark)
  end
  if panel.view=="coins" then
    self.small:draw(words:text(0,{panel.level}),128,8,self.pale)
    self.small:draw(words:text(1),128,24,self.pale)
    self.small:draw(words:text(2),104,52,self.white)
    self.small:draw(words:text(3),104,84,self.white)
    middle(4,8,112,152,panel.player.name)
    middle(5,8,152,152)
    digits(self,panel.total,112)
    digits(self,panel.paid,152)
  elseif panel.view=="how" then
    self.bold:draw(words:text(8),36,120,self.label)
    middle(11,8,40,240)
    middle(12,80,112,168)
    middle(13,80,152,168)
  elseif panel.view=="hint" then middle(9,8,136,240)
  else
    self.bold:draw(words:text(6),40,56,self.label)
    middle(10,8,120,240)
    -- One of the two pencils is half a wave ahead.
    self.pencils=self.pencils or assert(Animation.nanr(Ui.member(self.cart,path,17)))
    for i,at in ipairs({{72,56},{136,40}}) do
      local frame=Animation.frame(self.pencils,0,panel.tick*2+(i-1)*32)
      local key="up"..frame.cell_id
      self.cells[key]=self.cells[key] or Ui.cell(self.cart,path,15,16,frame.cell_id,14)
      self.cells[key](at[1]+frame.translate_x,at[2]+frame.translate_y)
    end
  end
end

-- The window of the message, with the frame from the options.
local function window(self,panel,top,lines)
  local id=panel.player.settings and panel.player.settings[6] or 0
  self.frame=self.frame or Ui.tiles(self.cart,frames,2+id,26+id,6,3)
  fill(self.paper,16,top*8,216,lines*16)
  for row=top-1,top+lines*2 do
    local first=row<top and 0 or row==top+lines*2 and 12 or 6
    for col=0,31 do
      local tile=col<2 and col or col>=29 and col-26 or 2
      if tile~=2 or first~=6 then block(self,self.frame,first+tile,1,1,col*8,row*8) end
    end
  end
end

local function clipped(x,y,w,h,draw)
  local sx,sy,sw,sh=g.getScissor()
  local ax,ay=g.transformPoint(x,y)
  local bx,by=g.transformPoint(x+w,y+h)
  g.intersectScissor(ax,ay,bx-ax,by-ay)
  draw()
  if sx then g.setScissor(sx,sy,sw,sh) else g.setScissor() end
end

local function message(self,panel)
  local words=panel.words
  if panel.box=="small" then
    window(self,panel,21,1)
    return self.text:draw(words.lines[1],16,168,self.ink)
  end
  window(self,panel,19,2)
  clipped(16,152,216,32,function()
    for i=1,2 do self.text:draw(words.lines[i],16,136+16*i-(words.scroll or 0),self.ink) end
  end)
  if words.pause then
    panel.game.hud:arrow((panel.tick-words.since)/30,panel.player.settings and panel.player.settings[6] or 0)
  end
end

local function menu(self,m)
  local last,width=#m.items,m.width
  local function line(y,tile)
    for x=0,width+8,8 do
      block(self,self.list,tile+(x==0 and 0 or x==width+8 and 2 or 1),1,1,m.x+x,m.y+y)
    end
  end
  line(0,m.choice==1 and 12 or 0)
  line(24*last,m.choice==last and 21 or 9)
  for i=1,last do
    local y,chosen=24*i-16,m.choice==i
    if i<last then line(24*i,chosen and 18 or m.choice==i+1 and 24 or 6) end
    for j=0,8,8 do
      block(self,self.list,chosen and 15 or 3,1,1,m.x,m.y+y+j)
      block(self,self.list,chosen and 17 or 5,1,1,m.x+width+8,m.y+y+j)
    end
    local lit=chosen and m.lit and 3 or 0
    fill(self.listInk[lit+3],m.x+8,m.y+y,width,16)
    self.bold:draw(m.items[i],m.x+8+width/2,m.y+y,{color=self.listInk[lit+1],shadow=self.listInk[lit+2],align="center"})
  end
end

local function yesNo(self,ask)
  for i=0,1 do
    local id=2+i*2+(ask.choice==i+1 and not ask.dark and 1 or 0)
    self.pictures[id+20]=self.pictures[id+20] or Ui.screen(self.cart,answers,1,id,0,{bank=-i})
    g.draw(self.pictures[id+20],ask.x,ask.y+32*i)
  end
end

local function numbers(self,panel)
  for i=0,4 do
    for axis,at in pairs({row={22,1+4*i},col={2+4*i,21}}) do
      local points,voltorbs=panel.sides.points[axis][i],panel.sides.voltorbs[axis][i]
      block(self,self.marks,floor(points/10)+1,1,1,at[1]*8,at[2]*8)
      block(self,self.marks,points%10+1,1,1,at[1]*8+8,at[2]*8)
      block(self,self.marks,203+voltorbs,1,2,at[1]*8+8,at[2]*8+8)
    end
  end
  for id,memo in pairs(panel.board.memo) do
    for i in pairs(memo) do
      block(self,self.marks,0x21+i,1,1,id%5*32+8+i%2*16,floor(id/5)*32+8+floor(i/2)*16)
    end
  end
end

local function cursor(self,panel)
  if panel.padFocus then
    local at=panel.pads[panel.pad]
    sprite(self,18,0,at[1],at[2],4)
  end
  if not panel.cursor then return end
  local at=panel.at
  local id=at==25 and 7 or at==26 and 4 or panel.padFocus and 24 or panel.pencil and 23 or 18
  local x,y=224,at==25 and 40 or 176
  if at<25 then x,y=8+at%5*32,8+floor(at/5)*32 end
  sprite(self,id,0,x,y,panel.pencil and 4 or 2)
end

function Art:lower(panel)
  local shade=panel.shade
  fill(self.ground,0,0,256,192)
  g.draw(self.board)
  for id,tile in pairs(panel.tiles) do block(self,self.cards,tile,3,3,8+id%5*32,8+floor(id/5)*32) end
  if shade and shade.table then cover(shade.at/16) end
  local function play(name,x,y)
    local s=panel.sprites[name]
    sprite(self,s.id,(panel.tick-s.at)*2,x,y)
  end
  if panel.panel then play("panel",128,96) end
  if panel.marking then
    for i=0,3 do
      local at,on=panel.pads[i],panel.board.memo[panel.at] and panel.board.memo[panel.at][i]
      sprite(self,toggles[i][on and 2 or 1],0,at[1],at[2])
    end
    if panel.doing=="memoPad" then play("back",224,128) end
  end
  play("quit",224,176)
  play("memo",224,40)
  cursor(self,panel)
  self.bold:draw(panel.words:text(panel.pencil and 7 or 6),224,32,self.label)
  self.bold:draw(panel.words:text(8),224,168,self.label)
  numbers(self,panel)
  if panel.sprites.burst then play("burst",panel.burst.x,panel.burst.y) end
  if shade and not shade.table then cover(shade.at/16) end
end

function Art:front(panel)
  if panel.box then message(self,panel) end
  if panel.menu then menu(self,panel.menu) end
  if panel.ask then yesNo(self,panel.ask) end
end

-- With one screen, the Coins stand at half their size beside the cards where
-- the Memo window opens, or on the left when a menu needs that place.
function Art:coins(panel)
  if panel.panel then return end
  local words=panel.words
  g.push()
  if panel.menu or panel.ask then g.translate(8,8) else g.translate(196,74) end
  g.scale(.5)
  fill({.1,.5,.4},0,0,112,16)
  self.small:draw(words:text(0,{panel.level}),56,0,self.pale)
  for i,amount in ipairs({panel.total,panel.paid}) do
    g.push()
    g.translate(0,18+60*(i-1))
    fill(self.paper,0,0,112,58)
    self.small:draw(words:text(i+3,panel.player.name),56,0,{color=self.dark.color,shadow=self.dark.shadow,
      align="center",spacing=13})
    g.translate(-152,0)
    digits(self,amount,27)
    g.pop()
  end
  g.pop()
end

local function dark(fade)
  if fade>0 then cover(fade) end
end

function Art:draw(panel)
  g.setColor(1,1,1)
  local fade=panel.upperFade
  local gone=fade and math.min(1,(panel.tick-fade.at)/4) or 1
  local veil=fade and (fade.out and gone or 1-gone) or 0
  if panel.game.dualScreen then
    panel.game:screen(1)
    self:upper(panel)
    dark(math.max(veil,panel.fade))
    panel.game:screen(2)
    self:lower(panel)
  else
    self:lower(panel)
    if panel.view=="coins" then self:coins(panel)
    else
      -- The pictures of the guide stand above their text.
      g.push()
      g.translate(32,0)
      g.scale(.75)
      self:upper(panel)
      dark(veil)
      g.pop()
    end
  end
  self:front(panel)
  dark(panel.fade)
end

return Art
