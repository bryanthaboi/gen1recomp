-- What the openings of trainer battles share: the flash, the fades that close
-- the upper screen, sprites that turn and grow, and the camera that closes in
-- on the field. An opening is a coroutine that yields once for every update of
-- its task (encounter_effect.c), 30 a second. Numbers are DS pixels.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local Maps=require("src.core.game4.Maps")
local Movement=require("src.core.game4.field.Movement")
local Transition=require("src.core.game4.battle.Transition")
local DSPipelines=require("src.mods.DSPipelines")
local Kit={path="a/1/0/9"}
Kit.__index=Kit
local floor,min,max=math.floor,math.min,math.max
local step=coroutine.yield

local function whole(v) return v<0 and math.ceil(v) or floor(v) end

-- EncounterEffectInterp, and EncounterEffectQuadInterp, which starts at a
-- speed of its own. Both hold their end. An update that reaches f=n is the
-- last, so a move takes n+1 updates.
function Kit.line(from,to,n)
  return function(f) return from+whole((to-from)*max(0,min(n,f))/n) end
end
function Kit.ease(from,to,speed,n)
  local bend=(to-from-speed*n)/(n*n)
  return function(f)
    f=max(0,min(n,f))
    return from+speed*f+bend*f*f
  end
end

function Kit.wait(n) for _=1,n do step() end end

-- play is the opening itself. paint draws its pictures over the field.
function Kit.new(game,play,paint,art)
  local image,lower=Transition.still(game)
  local self=setmetatable({game=game,paint=paint,image=image,lower=lower,
    tick=0,at=0,bright=0,below=0,art=art or {},cells={},screens={}},Kit)
  self.run=coroutine.create(play)
  self:advance()
  return self
end

-- EncounterEffect_StartFlash. The upper screen goes to white (1) or black (-1)
-- and back in three updates each, count times. The lower one fades in eight
-- to a color of its own and stays that way.
local flash={0,5,10,16,16,16,11,6,0,0}
function Kit:flash(upper,lower,count)
  self.flashing={from=self.at,upper=upper,lower=lower,count=count}
end

-- Until the update in which the opening sees that the flash is over.
function Kit:flashed()
  step()
  Kit.wait(3+10*self.flashing.count-(self.at-self.flashing.from-1))
end

-- Ends the opening on a color, for as long as the battle needs to load.
function Kit:finish(white)
  self.over=white and 1 or 0
  Kit.wait(3)
end

function Kit:advance()
  assert(coroutine.resume(self.run,self))
  local f=self.flashing
  if f then
    local age=self.at-f.from
    local n=age-3
    self.bright=f.upper*(n>=0 and n<10*f.count and flash[n%10+1] or 0)
    self.below=f.lower*2*max(0,min(8,age-1))
    if n>=10*f.count then self.flashing=nil end
  end
  self.at=self.at+1
  return coroutine.status(self.run)=="dead"
end

function Kit:update(dt)
  self.tick=self.tick+dt*Movement.rate
  while self.tick>=1-1e-6 do
    self.tick=self.tick-1
    if self:advance() then
      for _,name in ipairs {"image","lower","live","depth","layer"} do
        if self[name] then self[name]:release();self[name]=nil end
      end
      return true
    end
  end
  return false
end

-- ------- what is left to see of the upper screen, line by line

-- MirroredSectorWipe: four wedges close from the edges and the middle.
local function wedges(k,n)
  local function slope(angle)
    angle=floor(angle/16)*math.pi/2048
    return math.sin(angle)/math.cos(angle)
  end
  local near=floor(0x1FFF*k/n)
  local a,b=slope(near),slope(0x3FFF-near)
  return function(y)
    local d=y<96 and 96-y or y-95
    local p,q=min(127,floor(a*d)),min(127,floor(b*d))
    return 128-q,128-p,128+p,128+q
  end
end

-- CircleWipe around x=128.
local function circle(cy,from)
  return function(k,n)
    local r=floor((from*128+whole(-from*128/n)*k)/128)
    return function(y)
      local d=math.abs(y-cy)
      if d>=r then return 0,0 end
      local w=floor(math.sqrt(r*r-d*d))
      local left=max(0,128-w)
      return left,min(255,left+2*w)
    end
  end
end

-- RectWipe: black grows out of the middle.
local function box(k,n)
  local function side(from,to) return floor((from*128+whole((to-from)*128/n)*k)/128) end
  local l,t,r,b=side(128,0),side(96,0),side(128,255),side(96,192)
  return function(y)
    if y<t or y>=b then return 0,256 end
    return 0,l,r,256
  end
end

-- The palette fades of the openings, by their number on the cartridge, and
-- how many updates later than its last step each one reports its end.
local shutters={[16]={circle(96,0x100),1},[18]={circle(288,0x200),1},[24]={box,1},[34]={wedges,2}}

-- Closes the upper screen to black in n steps. Returns how many updates the
-- opening waits for it.
function Kit:shut(kind,n)
  self.closing={from=self.at,shape=shutters[kind][1],n=n}
  return n+shutters[kind][2]
end

function Kit:spans()
  local c=self.closing
  if not c then return self.mask end
  local k=self.at-1-c.from
  if k>=c.n then return function() return 0,0 end end
  return c.shape(k,c.n)
end

-- Everything outside of the spans is black.
local function cut(g,spans)
  g.setColor(0,0,0)
  local top,a,b,c,d=0,spans(0)
  for y=1,192 do
    local p,q,r,s
    if y<192 then p,q,r,s=spans(y) end
    if y==192 or p~=a or q~=b or r~=c or s~=d then
      local x=0
      for _,span in ipairs {{a,b},{c or b,d or b}} do
        if span[1]>x then g.rectangle("fill",x,top,span[1]-x,y-top) end
        x=max(x,span[2])
      end
      if x<256 then g.rectangle("fill",x,top,256-x,y-top) end
      top,a,b,c,d=y,p,q,r,s
    end
  end
  g.setColor(1,1,1)
end

-- ------- pictures

local function cover(g,level)
  if level==0 then return end
  local c=level>0 and 1 or 0
  g.setColor(c,c,c,min(16,math.abs(level))/16)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

local function canvas(depth)
  local image=love.graphics.newCanvas(512,384,{dpiscale=1,format=depth})
  if not depth then image:setFilter("nearest","nearest") end
  return image
end

-- files = {colors, tiles, cells, animation}
function Kit:sprite(files,sequence,x,y,scale,turn)
  local g=love.graphics
  self:cell(files,sequence)
  g.push()
  g.translate(floor(x),floor(y))
  if turn then g.rotate(turn%0x10000*math.pi/0x8000) end
  if scale then g.scale(scale) end
  self:cell(files,sequence)(0,0)
  g.pop()
end

function Kit:cell(files,sequence)
  local key=files[1]*4096+files[2]*8+sequence
  local cell=self.cells[key]
  if not cell then
    local cart=self.game.cart
    local bank=assert(Animation.nanr(Art.member(cart,Kit.path,files[4])))
    cell=Art.cell(cart,Kit.path,files[2],files[3],Animation.frame(bank,sequence,0).cell_id,files[1])
    self.cells[key]=cell
  end
  return cell
end

-- files = {colors, tiles, screen}
function Kit:screen(files,opts)
  local image=self.screens[files[3]]
  if not image then
    image=Art.screen(self.game.cart,Kit.path,files[2],files[3],files[1],opts)
    image:setWrap("repeat","clamp")
    self.screens[files[3]]=image
  end
  return image
end

-- What see-through sprites show between them is one picture: none of them
-- shines through another. within is a picture that cuts out the rest.
local cutter
function Kit:together(alpha,draw,within)
  local g=love.graphics
  self.layer=self.layer or canvas()
  g.push("all")
  g.setCanvas(self.layer)
  g.origin()
  g.clear(0,0,0,0)
  g.scale(2)
  draw()
  if within then
    cutter=cutter or g.newShader("vec4 effect(vec4 c, Image i, vec2 uv, vec2 at) { return vec4(Texel(i, uv).a); }")
    g.setShader(cutter)
    g.setBlendMode("multiply","premultiplied")
    g.draw(within,0,0)
  end
  g.pop()
  g.push("all")
  g.setBlendMode("alpha","premultiplied")
  g.setColor(alpha,alpha,alpha,alpha)
  g.draw(self.layer,0,0,0,.5)
  g.pop()
end

-- ------- the field

-- Draws the field again with the camera nearer by self.closer. The scene takes
-- a camera like that from whatever legend is on the map. A map that is drawn
-- without perspective doesn't change.
local function approach(self)
  local game=self.game
  local map,world,scene=game.player.map,game.world,game.scene
  local base=scene and Maps.cameras[world:camera(map)]
  self.seen=self.closer
  if not base or base.inv==0 then return end
  local distance=1/base.inv+self.closer
  self.behind=distance<=8
  if self.behind then return end
  local shot={}
  for k,v in pairs(base) do shot[k]=v end
  shot.fov=base.fov or math.atan(96*base.inv)*32768/math.pi
  shot.inv,shot.zoom=1/distance,scene.zoom
  self.live,self.depth=self.live or canvas(),self.depth or canvas("depth24")
  self.cast=self.cast or game:cast()
  local g=love.graphics
  g.push("all")
  g.reset()
  g.setCanvas {self.live,depthstencil=self.depth}
  g.clear(0,0,0,1,0,1)
  local legend=world.legend
  world.legend={view=function() return shot end,models=function() return {} end}
  DSPipelines.draw(game,scene,function()
    scene:draw(map,self.cast[1].x,self.cast[1].z,self.cast,game.time)
  end,function() scene:overlay() end,true)
  world.legend=legend
  g.pop()
end

-- shift says how far to the left a line has moved.
function Kit:field(g,shift)
  if self.closer and self.closer~=self.seen then approach(self) end
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  if self.behind then return end
  local image=self.live or self.image
  if not shift then return g.draw(image,0,0,0,.5) end
  self.strip=self.strip or g.newQuad(0,0,512,2,512,384)
  for y=0,191 do
    self.strip:setViewport(0,y*2,512,2)
    g.draw(image,self.strip,-shift(y),y,0,.5)
  end
end

function Kit:draw()
  if not self.image then return end
  local g=love.graphics
  g.push("all")
  g.setColor(1,1,1)
  if self.game.dualScreen then
    self.game:screen(2)
    if self.lower then g.draw(self.lower) end
    g.scale(2)
    cover(g,self.over and self.over*32-16 or self.below)
    self.game:screen(1)
  else g.scale(2) end
  -- Unpack the pictures while the first flash is on.
  for _,files in ipairs(self.art) do self:cell(files,0) end
  self.art={}
  if self.over then cover(g,self.over*32-16)
  else
    self:paint(g)
    local spans=self:spans()
    if spans then cut(g,spans) end
    cover(g,self.bright)
  end
  g.pop()
end

return Kit
