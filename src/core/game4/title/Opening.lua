-- src/intro_movie.c
local Art=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
local Opening={}
Opening.__index=Opening
local path="a/2/6/2"
local fieldStart,townStart,finaleStart=1263,1780,3283
Opening.rate,Opening.duration,Opening.skippable,Opening.white=60,4035,220,31

function Opening.new(cart)
  return setmetatable({cart=cart,images={},cells={},animations={}},Opening)
end

function Opening:screen(game,n)
  if game.dualScreen then game:screen(n)
  elseif n~=self.single then return false end
  love.graphics.setColor(1,1,1)
  return true
end

function Opening:image(tile,map,pal,opaque,width,height)
  local key=table.concat({tile,map,pal,opaque and 1 or 0,width or 256,height or 192},"/")
  if not self.images[key] then
    self.images[key]=Art.screen(self.cart,path,tile,map,pal,
      {opaque=opaque,width=width,height=height,blocks=true})
  end
  return self.images[key]
end

function Opening:sprite(tile,cell,pal,index,x,y,palette)
  local key=table.concat({tile,cell,pal,index,palette or -1},"/")
  self.cells[key]=self.cells[key] or Art.cell(self.cart,path,tile,cell,index,pal,palette)
  self.cells[key](x,y)
end

local function animate(self,tile,sequence,tick,x,y,upright)
  self.animations[tile]=self.animations[tile] or assert(Animation.nanr(Art.member(self.cart,path,tile+1)))
  local f=Animation.frame(self.animations[tile],sequence,tick)
  if not f then return end
  local g=love.graphics
  g.push()
  g.translate(x+f.translate_x,y+f.translate_y)
  if not upright then
    if f.rotation~=0 then g.rotate(f.rotation*math.pi/32768) end
    g.scale(f.scale_x/4096,f.scale_y/4096)
  end
  self:sprite(tile,tile+2,tile-1,f.cell_id,0,0)
  g.pop()
end

local floor=math.floor
local function truncate(v) return (math.modf(v)) end
local function clamp(t)
  return math.max(0,math.min(1,t))
end

function Opening:fade(brightness,opacity)
  if opacity<=0 then return end
  local g=love.graphics
  g.setColor(brightness,brightness,brightness,clamp(opacity))
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

-- src/screen_fade_effects.c:890
function Opening.level(n,steps,from,to)
  if n<=0 then return from/16 end
  if n>=steps then return to/16 end
  local delta=truncate((to-from)*128/steps)
  return floor((from*128+delta*n)/128)/16
end

-- src/intro_movie_scenes_lib.c:101
function Opening:blend(image,ev,x,y)
  local g=love.graphics
  local a,b=math.min(16,ev)/16,math.min(16,31-ev)/16
  g.push("all")
  g.setBlendMode("alpha","premultiplied")
  g.setColor(a,a,a,1-b)
  g.draw(image,x or 0,y or 0)
  g.pop()
end

-- src/intro_movie_scenes_lib.c:469
function Opening:wipe(t,opening,white)
  t=floor(t)
  if t<0 or t>=7 then return end
  local g=love.graphics
  local ink=white and 1 or 0
  g.setColor(ink,ink,ink)
  local slope=t>0 and 1/math.tan(t*math.pi/8)
  for y=0,191 do
    local x=127
    if y>0 then x=t==0 and 256 or math.max(0,math.min(255,127+truncate((y-1)*slope))) end
    if opening then g.rectangle("fill",0,y,x,1)
    else g.rectangle("fill",x,y,256-x,1) end
  end
  g.setColor(1,1,1)
end

local function scroll(image,x,y)
  local w,h=image:getDimensions()
  local left,top=-(x%w),-(y%h)
  for dx=left,255,w do
    for dy=top,191,h do love.graphics.draw(image,dx,dy) end
  end
end

-- Each copyright card takes its palette from the scene it fades into.
local gold={top=6, bottom=7, topPal=0, bottomPal=1, maps={15,18,17,16}, sprite=24}
local silver={top=8, bottom=9, topPal=2, bottomPal=3, maps={19,22,21,20}, sprite=28}

-- src/intro_movie_scene_1.c:94
local function sunrise(self,game,field)
  local art=self.cart.version=="soulsilver" and silver or gold
  local g=love.graphics
  local t=floor(field/2)
  local moved=math.max(0,math.min(240,field-444))
  self.single=t<110 and 1 or 2
  for i=1,2 do
    if self:screen(game,i) then
      if t<110 then
        g.clear(0,0,0,1,0,1)
        local ev=31-math.min(31,floor(math.max(0,t-29)*31/60))
        if i==1 then self:blend(self:image(4,14,art.topPal,false),ev)
        else self:blend(self:image(5,13,art.bottomPal,false,256,256),ev,0,-128) end
      else
        if t>=221 then
          if i==1 then g.draw(self:image(art.top,art.maps[1],art.topPal,true))
          else
            g.draw(self:image(art.bottom,art.maps[2],art.bottomPal,true))
            scroll(self:image(art.bottom,art.maps[3],art.bottomPal,false,256,256),0,-floor(moved*16/240))
            if t>=222 then animate(self,art.sprite,0,math.max(0,2*(t-223)),128,96) end
            scroll(self:image(art.bottom,art.maps[4],art.bottomPal,false,256,256),0,-floor(moved*32/240))
            if t>=471 then animate(self,art.sprite,1,2*(t-471),128,96) end
          end
        end
        if i==2 and t<301 then
          self:blend(self:image(5,13,art.bottomPal),31-floor(math.max(0,t-221)*31/80))
        end
        self:fade(1,Opening.level(t-560,65,0,16))
      end
    end
  end
end

-- src/intro_movie_scene_2.c:119
local flowerTimes={1,8,16,24,28,32,34,38,42,48}
local function meadow(self,game,field)
  self.single=1
  local t=floor((field-1)/2)
  local function moved(now)
    return truncate(192*clamp((now-56)/5)),
      truncate(32*clamp((now-65)/90))+truncate(64*clamp((now-155)/7))+truncate(32*clamp((now-162)/66)),
      truncate(128*clamp((now-228)/10))
  end
  local rise,pan,drop=moved(t)
  local spriteRise,spritePan,spriteDrop=moved(t-1)
  local rush=64*field
  for i=1,2 do
    if self:screen(game,i) then
      if i==1 then
        if t<61 then scroll(self:image(33,35,32,true,256,256),0,rush) end
        scroll(self:image(33,37,32,false,512,512),pan,320-rise-drop)
        for j=0,5 do
          self:sprite(74,76,73,j,64+floor(j/3)*256-spritePan,-96+spriteRise+spriteDrop)
        end
        scroll(self:image(33,38,32,false,256,256),pan,192-rise-math.min(drop,64))
      elseif t<64 then scroll(self:image(34,36,31,true,256,256),0,rush) end
      for j,start in ipairs(flowerTimes) do
        if t>start and t<=start+30 then
          animate(self,78,(j-1)%4,2*(t-start-1),128,i==1 and 192 or 0,true)
        end
      end
      if t<4 then self:fade(1,Opening.level(t,3,16,0)) end
      if i==2 then self:fade(0,Opening.level(t-56,8,0,16))
      elseif t>=245 then self:fade(1,1)
      else self:wipe(t-238,false,true) end
    end
  end
end

function Opening:draw(game,field)
  field=floor(field)
  if field<fieldStart then sunrise(self,game,field)
  elseif field<townStart then meadow(self,game,field-fieldStart)
  elseif field<finaleStart then
    require("src.core.game4.title.OpeningTown").draw(self,game,field-townStart)
  else
    require("src.core.game4.title.OpeningFinale").draw(self,game,field-finaleStart)
  end
end

return Opening
