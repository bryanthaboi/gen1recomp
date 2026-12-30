-- The two screens the Pokéathlon plays on, and everything its scenes share.
-- It takes the game's place as a full field panel (game.menu, game.fieldPanel)
-- and runs one coroutine, which shows one scene after another:
--
--   Ui.open(game,function(ui) local mons=ui:run(Box.new(ui)) ... end,done)
--
-- A scene is a table with any of these; all are called with a colon:
--   tick()          once every 1/30 second
--   key(name)       a key or button went down: up down left right z x select
--   touch(x,y)      the touch screen was touched, 0-255 and 0-191
--   top() bottom()  draw a screen, 256x192, on black
-- ui:run(scene) returns scene.result once the scene has set scene.done.
-- scene.thread, if any, is a coroutine continued after every tick; in it
-- ui:wait, ui:fade, ui:say and ui:hold pause until they are over. The scene is
-- done when it ends.
--
-- With only one screen both are shown, one above the other at half the size.
local Input=require("src.core.Input")
local Movement=require("src.core.game4.field.Movement")
local Preferences=require("src.core.game4.Preferences")
local Sound=require("src.core.game4.field.Sound")
local Font=require("src.core.game4.Font")
local Art=require("src.core.game4.UiArt")
local Widgets=require("src.core.game4.battle.Widgets")
local Data=require("src.core.game4.pokeathlon.Data")
local Sprites=require("src.core.game4.pokeathlon.Sprites")
local Box=require("src.core.game4.pokeathlon.MessageBox")
local g=love and love.graphics
local floor=math.floor
local Ui={}
Ui.__index=Ui
Ui.sounds={select=1500,decide=1501}

local names={escape="x",backspace="x",["return"]="z",space="z",z="z",x="x",up="up",down="down",left="left",
  right="right",select="select"}
local buttons={z="a",x="b"}

function Ui.new(game)
  local self=setmetatable({game=game,cart=game.cart,player=game.player,audio=game.audio,time=0,tick=0,
    light={top=0,bottom=0},wiped={},fades={},shared={},random=game.random or math.random},Ui)
  self.font,self.speech,self.bold=Font.new(self.cart),Font.new(self.cart,1),Font.new(self.cart,4)
  self.ink=Widgets.colors(self.cart,"a/0/1/6",7)
  self.box=Box.new(self)
  return self
end

-- flow runs until it returns; done is called with what it returned.
function Ui.open(game,flow,done)
  local self=Ui.new(game)
  self.flow,self.done=coroutine.create(flow),done
  game.menu,game.fieldPanel=self,true
  self:continue()
  return self
end

function Ui:continue()
  local ok,result=coroutine.resume(self.flow,self)
  if not ok then error(debug.traceback(self.flow,result),0) end
  if coroutine.status(self.flow)=="dead" then
    if self.game.menu==self then self.game.menu,self.game.fieldPanel=nil,nil end
    if self.done then self.done(result) end
  end
end

function Ui:run(scene)
  self.scene=scene
  while not scene.done do coroutine.yield() end
  return scene.result
end

-- ------- time

local function run(self)
  self.tick=self.tick+1
  for screen,fade in pairs(self.fades) do
    fade.at=fade.at+1
    if fade.wipe then self.wiped[screen]=math.max(0,math.min(1,fade.at/fade.ticks))
    else self.light[screen]=fade.from+(fade.to-fade.from)*math.min(1,fade.at/fade.ticks) end
    if fade.at>=fade.ticks then self.fades[screen]=nil end
  end
  self.box:tick()
  local x,y=self:pointer()
  self.held=x and {x=x,y=y} or nil
  local scene=self.scene
  if scene and not scene.done then
    if scene.tick then scene:tick() end
    if scene.thread and not scene.done then
      local ok,err=coroutine.resume(scene.thread,scene)
      if not ok then error(debug.traceback(scene.thread,err),0) end
      if coroutine.status(scene.thread)=="dead" then scene.done=true end
    end
  end
  if not scene or scene.done then self:continue() end
end

function Ui:update(dt)
  self.time=self.time+dt*Movement.rate
  while self.time+1e-6>=1 do
    self.time=self.time-1
    run(self)
    if self.game.menu~=self then return end
  end
end

-- These three are for a scene's own coroutine.
function Ui:wait(ticks) for _=1,ticks do coroutine.yield() end end
function Ui:hold(test) while test() do coroutine.yield() end end
-- to is -1 for black, 1 for white and 0 for the picture; screen is top, bottom
-- or nil for both.
function Ui:dim(to,ticks,screen)
  for _,name in ipairs(screen and {screen} or {"top","bottom"}) do
    if ticks<=0 then self.light[name],self.fades[name]=to,nil
    else self.fades[name]={from=self.light[name],to=to,at=0,ticks=ticks} end
  end
end
function Ui:fade(to,ticks,screen)
  self:dim(to,ticks,screen)
  while next(self.fades) do coroutine.yield() end
end
-- How most events begin: out of black, the picture comes down over the upper
-- screen and then over the lower one.
function Ui:reveal(ticks)
  self.light.top,self.light.bottom=0,0
  self.wiped.top,self.wiped.bottom=0,0
  self.fades.top={wipe=true,at=0,ticks=ticks}
  self.fades.bottom={wipe=true,at=-ticks,ticks=ticks}
end
-- Writes a message of the course in the box and waits until it was read.
function Ui:say(number,args,bank)
  self.box:message(bank or 309,number,args)
  while self.box:busy() do coroutine.yield() end
end

-- ------- input

local function accept(self,key)
  if self.box:key(key) then return end
  local scene=self.scene
  if scene and scene.key and not scene.done and not next(self.fades) then scene:key(key) end
end
function Ui:keypressed(key)
  key=names[key]
  if key then accept(self,key) end
end

-- From the 512x384 the game draws on to the touch screen, or nothing.
local function inside(self,x,y)
  if self.game.dualScreen then x,y=x/2,y/2 else x,y=x-128,y-192 end
  if x>=0 and y>=0 and x<256 and y<192 then return floor(x),floor(y) end
end

function Ui:mousepressed(x,y)
  local u,v=inside(self,x,y)
  if self.box:key("touch") then return end
  if not u then return end
  self.touching,self.held=true,{x=u,y=v}
  local scene=self.scene
  if scene and scene.touch and not scene.done and not next(self.fades) then scene:touch(u,v) end
end

-- Where the finger, stylus or mouse is now, after a touch began on the touch
-- screen. ui.held has the same, once per tick.
function Ui:pointer()
  if not self.touching then return end
  local mouse=require("src.core.ds.Companion").mouse()
  if self.finger then return self.finger() end
  if not mouse or not mouse.isDown(1) then self.touching=false;return end
  local x,y=mouse.getPosition()
  x,y=Preferences.touch(x,y,self.game.dualScreen)
  if not x then return end
  return inside(self,x,y)
end
function Ui:down(key) return Input:isDown(buttons[key] or key) end

-- ------- sound

-- pitch is how much higher, in the cartridge's 64ths of a semitone.
function Ui:effect(id,pitch,level) return Sound.effect(self,id,pitch and 2^(pitch/768) or nil,level) end
function Ui:stopEffect(id) if self.audio and self.audio.stopEffect then self.audio:stopEffect(id) end end
function Ui:playing(id) return self.audio and self.audio.effectPlaying and self.audio:effectPlaying(id) or false end
function Ui:cry(species) return Sound.cry(self,species,"plain") end
function Ui:crying() return self.audio and self.audio.cryPlaying and self.audio:cryPlaying() or false end
function Ui:music(id) if self.audio and self.audio.play then self.audio:play(id,true) end end
function Ui:fadeMusic(ticks) if self.audio and self.audio.fadeMusic then self.audio:fadeMusic(0,ticks) end end
-- The music of a round; it begins when the word "Start" has gone.
function Ui:startMusic() self:music(self.eventMusic or 1137) end
function Ui:stopMusic() if self.audio and self.audio.stopMusic then self.audio:stopMusic() end end

-- ------- drawing

function Ui:text(bank,number,args) return Data.text(self.game,bank,number,args) or "" end
-- Pictures and sprites are made once and kept as long as the Pokéathlon runs.
function Ui:image(path,tiles,map,pal,opts)
  local key=table.concat({path,tiles,map,pal,opts and opts.key or ""},":")
  if not self.shared[key] then self.shared[key]=Art.screen(self.cart,path,tiles,map,pal,opts) end
  return self.shared[key]
end
function Ui:sprites(path,pal,char,cell,anim)
  local key=table.concat({"sprites",path,pal,char,cell,anim},":")
  if not self.shared[key] then
    self.shared[key]=Sprites.new(self.cart,path,{pal=pal,char=char,cell=cell,anim=anim})
  end
  return self.shared[key]
end
-- The pictures of a/1/5/3, which every event uses. Lower ones have palette 0,
-- upper ones palette 10.
function Ui:hud()
  if not self.common then
    local function lower(first,pal) return self:sprites("a/1/5/3",pal or 0,first+2,first+1,first) end
    self.common={count=lower(1),ring=lower(4),shadow=lower(7),topTimer=self:sprites("a/1/5/3",10,13,12,11),
      lap=lower(14),record=lower(17),timer=lower(20),last=lower(23),topDigits=lower(26,10),start=lower(29),
      topStart=lower(32,10),mark=lower(35)}
  end
  return self.common
end
function Ui:icon(mon,x,y,time)
  self.widgets=self.widgets or Widgets.new(self.cart)
  self.widgets:icon(mon,x,y,time or 0)
end
-- One picture of a person's billboard (a/0/8/1), 32x32 with its middle at x,y.
-- They are numbered as they lie in the file.
function Ui:person(member,pose,x,y,sx,sy)
  local key="person:"..member..":"..pose
  if not self.shared[key] then
    local Nitro=require("src.core.game4.Nitro")
    local set=Nitro.textures(self.cart:member("a/0/8/1",member))
    local tex=set.textureByIndex[pose] or set.textureByIndex[0]
    local data=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,set.paletteByIndex[0]))
    self.shared[key]=g.newImage(data)
    self.shared[key]:setFilter("nearest","nearest");data:release()
  end
  g.draw(self.shared[key],x,y,0,sx or 1,sy or 1,16,16)
end
-- The colours of a palette file, 16 to a bank, counted from 0.
function Ui:palette(path,id)
  local key="palette:"..path..":"..id
  if not self.shared[key] then self.shared[key]=Widgets.colors(self.cart,path,id) end
  return self.shared[key]
end
-- Text in the window's own ink. opts: ink and shade are other entries of its
-- palette, colors another palette with bank, font and align as Font:draw.
function Ui:write(text,x,y,opts)
  opts=opts or {}
  local font,colors,bank=opts.font or self.font,opts.colors or self.ink,(opts.bank or 0)*16
  font:draw(text,x,y,{color=colors[bank+(opts.ink or 1)],shadow=colors[bank+(opts.shade or 2)],align=opts.align,
    spacing=opts.spacing})
end

-- One line in a window w pixels wide, in the way its message asks for. Twice
-- as high means that every row but the two empty ones at the top comes twice.
function Ui.place(font,line,how,x,y,w,opts)
  local left=how and how.center and x+math.max(0,math.floor((w-font:width(line))/2)) or x
  if not (how and how.tall) then return font:draw(line,left,y,opts) end
  g.push();g.translate(0,y-2);g.scale(1,2)
  font:draw(line,left,0,opts)
  g.pop()
end
-- A message in a window w pixels wide, centred and enlarged as in the original.
function Ui:message(bank,number,args,x,y,w,opts)
  opts=opts or {}
  local font,colors,at=opts.font or self.font,opts.colors or self.ink,(opts.bank or 0)*16
  local ink={color=colors[at+(opts.ink or 1)],shadow=colors[at+(opts.shade or 2)]}
  local layout,n=Data.layout(self.cart,bank,number),0
  for line in (self:text(bank,number,args).."\n"):gmatch("([^\n\r\f]*)[\n\r\f]") do
    n=n+1
    Ui.place(font,line,layout[n],x,y+16*(n-1),w,ink)
  end
end

-- An empty message window of w by h tiles at x,y, in the player's own frame.
function Ui:frame(x,y,w,h)
  local id=(self.player.settings or {})[6] or 0
  local key="frame:"..id
  local sheet=self.shared[key]
  if not sheet then
    sheet={image=Art.tiles(self.cart,"a/0/3/8",2+id,26+id,6,3)}
    for i=0,17 do sheet[i]=g.newQuad(i%6*8,floor(i/6)*8,8,8,48,24) end
    self.shared[key]=sheet
  end
  g.setColor(1,1,1)
  g.rectangle("fill",x,y,w*8,h*8)
  for row=-1,h do
    local first=row<0 and 0 or row==h and 12 or 6
    for col=-2,w+2 do
      local t=col<0 and col+2 or col>=w and col-w+3 or 2
      if t~=2 or first~=6 then g.draw(sheet.image,sheet[first+t],x+col*8,y+row*8) end
    end
  end
end

local function shade(light)
  if light==0 then return end
  local c=light>0 and 1 or 0
  g.setColor(c,c,c,math.abs(light))
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end
local function screen(self,name)
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  local scene=self.scene
  if scene and scene[name] then scene[name](scene) end
  if self.box.screen==name then self.box:draw() end
  g.setColor(1,1,1)
  shade(self.light[name])
  local seen=self.wiped[name]
  if seen and seen<1 then
    g.setColor(0,0,0);g.rectangle("fill",0,seen*192,256,192-seen*192);g.setColor(1,1,1)
  end
end

-- A picture of 256x192 whose corner is at x,y, with nothing outside of it.
local function framed(self,name,x,y)
  local sx,sy,sw,sh=g.getScissor()
  g.push()
  g.translate(x,y)
  local ax,ay=g.transformPoint(0,0)
  local bx,by=g.transformPoint(256,192)
  g.setScissor(ax,ay,bx-ax,by-ay)
  screen(self,name)
  g.pop()
  if sx then g.setScissor(sx,sy,sw,sh) else g.setScissor() end
end

function Ui:draw()
  if self.game.dualScreen then
    self.game:screen(1);screen(self,"top")
    self.game:screen(2);screen(self,"bottom")
  else
    g.setColor(0,0,0);g.rectangle("fill",0,0,256,192);g.setColor(1,1,1)
    g.push()
    g.scale(.5)
    framed(self,"top",128,0)
    framed(self,"bottom",128,192)
    g.pop()
  end
end

return Ui
