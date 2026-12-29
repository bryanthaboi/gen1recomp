-- MB_COMM_SYS sends archive 142 to the Poké Transfer partner. Use those
-- layouts, NCER digits, bow, TEX0 effect strips and SDAT directly.
local Art=require("src.core.game4.UiArt")
local Graphics=require("src.import.gen5.Graphics")
local Nitro=require("src.core.game4.Nitro")
local Narc=require("src.import.gen5.Narc")
local Volume=require("src.core.ds.Volume")
local single=require("src.core.game5.native.Slingshot").single
local TransferArt={}
TransferArt.__index=TransferArt
local floor=math.floor
local function read(path,offset,n)
  local f=assert(io.open(path,"rb"))
  if offset then f:seek("set",offset) end
  local bytes=f:read(n or "*a")
  f:close()
  return assert(bytes)
end

local function image(w,h,bytes)
  local data=love.image.newImageData(w,h,"rgba8",bytes)
  local obj=love.graphics.newImage(data)
  data:release()
  obj:setFilter("nearest","nearest")
  return obj
end

-- This one map is an affine screen, with one-byte tile indices.
local function bow(member)
  local tiles=Graphics.ncgr(member(9))
  local colors=Graphics.nclr(member(8)).colors
  local m=Graphics.reader(member(10))
  local start=m:section("NRCS")+20
  local pal={[0]=string.char(0,0,0,0)}
  for i=2,#colors do
    local c=colors[i]
    pal[i-1]=string.char(c.r,c.g,c.b,255)
  end
  local out={}
  for y=0,191 do
    for x=0,255 do
      local tile=m:u8(start+floor(y/8)*32+floor(x/8))
      out[#out+1]=pal[tiles:getPixel(tile,x%8,y%8)]
    end
  end
  return image(256,192,table.concat(out))
end

local function strip(data,w)
  local set=Nitro.textures(data)
  local tex=set.textureByIndex[0]
  tex.clear=true
  local pixels=Nitro.pixels(set,tex,set.paletteByIndex[0])
  local g=love.graphics
  local frames={image=image(tex.width,tex.height,pixels)}
  w=w or 32
  for y=0,tex.height-1,32 do
    for x=0,tex.width-1,w do
      frames[#frames+1]=g.newQuad(x,y,w,32,tex.width,tex.height)
    end
  end
  return frames
end

function TransferArt.new(game)
  local path=game.native.paths.data
  local member=Narc.open(read(path.."/data/a/1/4/2")).member
  local self=setmetatable({game=game,palettes=read(path.."/arm9_dec.bin",0x9a474,494),
    textures={},digits={},icons={}},TransferArt)
  local lab={member=function(_,_,i) return member(i) end}
  self.deck=Art.screen(lab,"",2,3,1,{opaque=true})
  self.meadow=Art.screen(lab,"",5,6,4,{opaque=true})
  self.rim=Art.screen(lab,"",5,7,4)
  self.bow=bow(member)
  for i=0,9 do self.digits[i]=Art.cell(lab,"",12,13,i,11) end
  for i=15,37 do self.textures[i]=strip(member(i),i>=32 and i<=36 and 128 or nil) end
  self.sdat=member(0)
  return self
end

function TransferArt:audio()
  local bank={readSound=function() return self.sdat end,linearPan=true,
    soundProfile={name="Poké Transfer",lastSong=1000,firstJingle=1300,lastJingle=1300,
      firstEffect=1350,lastEffect=1365}}
  local opts=self.game.host
  return require("src.core.game5.Audio").new(bank,{audioMode=opts.audioMode,
    musicVol=Volume.get(opts,5,"musicVol"),sfxVol=Volume.get(opts,5,"sfxVol")})
end

function TransferArt:icon(row,x,y,tick,flip,scale)
  local id=row.species
  if not self.icons[id] then
    local frames={}
    for i=0,1 do
      frames[i]=Art.tiles(self.game.cart,"a/0/0/7",id*2+7,0,4,4,
        {palette=self.palettes:byte(id+1)%16,first=i*16,
          ramp=require("src.mods.DSSprites").monRamp(id)})
    end
    self.icons[id]=frames
  end
  scale=scale or 1
  love.graphics.draw(self.icons[id][floor(tick/14)%2],floor(x),floor(y),
    0,flip and -scale or scale,scale,16,16)
end

function TransferArt:draw(id,frame,x,y,scale,rot)
  local strip=self.textures[id]
  local width=id>=32 and id<=36 and 128 or 32
  love.graphics.draw(strip.image,strip[1+frame%#strip],floor(x),floor(y),rot or 0,
    scale or 1,scale or 1,width/2,16)
end

local function stringLine(x,y,tx,ty)
  local g=love.graphics
  g.setColor(0.1,0.18,0.2)
  g.setLineStyle("rough")
  g.setLineWidth(2)
  g.line(x,y,tx,ty)
  g.setColor(0.95,0.97,1)
  g.setLineWidth(1)
  g.line(x,y,tx,ty)
  g.setColor(1,1,1)
end

local function drawBow(self,play)
  local g=love.graphics
  local grip=play.grip or {x=128,y=70}
  stringLine(38,88,grip.x,grip.y)
  stringLine(218,88,grip.x,grip.y)
  g.draw(self.bow)
  if play.cooldown<=4 and not play.finished then
    self:draw(play.streak>=3 and 22 or 21,0,grip.x,grip.y,1.35)
  end
end

local function drawScore(self,play,x,y)
  local g=love.graphics
  g.push()
  g.translate(x,y)
  g.scale(.68,.68)
  local score=tostring(play.score)
  for i=1,#score do self.digits[tonumber(score:sub(i,i))]((i-1)*16,0) end
  g.pop()
end

function TransferArt:lower(play)
  local g=love.graphics
  g.draw(self.deck)
  drawBow(self,play)
  for i,row in ipairs(play.caught) do self:icon(row,20+(i-1)*24,170,play.tick,false,0.75) end
  drawScore(self,play,198,169)
  if not play.grip and not play.finished and (play.shots==0 or play.tick<180) then
    self.game.small:draw("Drag the ball back, then release.",128,110,
      {align="center",color={1,1,1},shadow={0,0.20,0.22}})
  end
end

function TransferArt:upper(play)
  local g=love.graphics
  g.draw(self.meadow)
  for _,m in ipairs(play.creatures) do
    if not m.caught then
      self:draw(15,0,m.x,m.base+6,1-(m.base-m.y)/110)
      if m.jump or m.sleep then
        self:icon(m.row,m.x,m.y-1,play.tick,m.flip)
        if m.sleep then self:draw(31,floor(play.tick/14),m.x+10,m.y-14) end
      end
    end
  end
  for i,p in ipairs(play.sites) do
    local dx=p.shake and floor(math.sin(p.shake*1.6)*2) or 0
    self:draw(19,0,p.x,p.y+5)
    self:draw(p.bush and 16 or 17,floor(play.tick/16)+i,p.x+dx,p.y-2)
  end
  if play.cloud then self:draw(20,2,play.cloud.x,play.cloud.y,1.5) end
  for _,e in ipairs(play.effects) do
    local strip=self.textures[e.id]
    self:draw(e.id,floor(e.t/e.life*#strip),e.x,e.y)
  end
  if play.grip and play.grip.y>=77 then
    self:draw(23,floor(play.tick/5)%6,play.aim.x,play.aim.y)
  end
  g.draw(self.rim)
  g.setColor(.16,.18,.2)
  g.rectangle("fill",56,21,145,3)
  local fraction=play.left/7200
  if fraction>.5 then g.setColor(.45,1,.25)
  elseif fraction>.2 then g.setColor(1,.82,.16)
  else g.setColor(1,.25,.13) end
  g.rectangle("fill",56,21,math.ceil(fraction*145),2)
  g.setColor(1,1,1)
  if play.tick<110 then self:draw(32,math.min(2,floor(play.tick/36)),128,98)
  elseif play.tick<150 then self:draw(33,0,128,98)
  elseif play.finished then self:draw(play.left==0 and 34 or 35,0,128,98) end
end

-- Keep the entire field, including the timer, reticle and countdown.
-- The original deck surrounds it, with three caught icons on each side.
local center={align="center",color={1,1,1},shadow={0,0.20,0.22}}
function TransferArt:single(play)
  local game,g=self.game,love.graphics
  g.draw(self.deck)
  g.push("all")
  g.translate(128,single.bowY)
  g.scale(single.bowScale)
  g.translate(-128,-70)
  drawBow(self,play)
  g.pop()

  g.push("all")
  g.translate(single.fieldX,0)
  g.scale(single.fieldScale)
  local x,y=g.transformPoint(0,0)
  local right,bottom=g.transformPoint(256,192)
  g.intersectScissor(x,y,right-x,bottom-y)
  self:upper(play)
  g.pop()

  for i,row in ipairs(play.caught) do
    self:icon(row,i<=3 and 16 or 240,24+((i-1)%3)*48,play.tick)
  end
  game.small:draw(("%d / 6"):format(#play.caught),32,149,center)
  if not play.finished then game.options.buttons:draw("Quit",0,168,64,false,true) end
  -- The deck already includes the SCORE label in its right panel.
  drawScore(self,play,219-5*(#tostring(play.score)-1),171)
  if not play.grip and not play.finished and play.shots==0 then
    game.small:draw("Pull down and release",128,172,center)
  end
  for _,ball in ipairs(play.balls) do
    local t=ball.t/ball.duration
    local bx,by=single.ball(ball)
    local scale=single.bowScale+(single.fieldScale-single.bowScale)*t
    self:draw(ball.gold and 22 or 21,floor(ball.t/2)%6,bx,by,
      (1.35-t*.5)*scale,t*math.pi*2)
  end
end

function TransferArt:render(play,screen)
  if screen==1 then self:upper(play) else self:lower(play) end
  for _,ball in ipairs(play.balls) do
    local t=ball.t/ball.duration
    self:draw(ball.gold and 22 or 21,floor(ball.t/2)%6,ball.x,ball.y-(screen-1)*192,
      1.35-t*.5,t*math.pi*2)
  end
end

return TransferArt
