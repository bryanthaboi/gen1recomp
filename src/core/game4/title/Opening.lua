-- Non-interactive sequence before the title. All timing is relative to
-- the first copyright frame. The scene clock is 30 Hz, sprite keys 60 Hz.
local Art=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
local Opening={}
Opening.__index=Opening
local path="a/2/6/2"
local fieldStart,townStart,finaleStart=634,891,1641
Opening.duration=finaleStart+382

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

local function animate(self,tile,sequence,tick,x,y)
  self.animations[tile]=self.animations[tile] or assert(Animation.nanr(Art.member(self.cart,path,tile+1)))
  local f=Animation.frame(self.animations[tile],sequence,tick)
  if not f then return end
  local g=love.graphics
  g.push()
  g.translate(x+f.translate_x,y+f.translate_y)
  if f.rotation~=0 then g.rotate(f.rotation*math.pi/32768) end
  g.scale(f.scale_x/4096,f.scale_y/4096)
  self:sprite(tile,tile+2,tile-1,f.cell_id,0,0)
  g.pop()
end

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

local function scroll(image,x,y)
  local w,h=image:getDimensions()
  local left,top=-(x%w),-(y%h)
  for dx=left,255,w do
    for dy=top,191,h do love.graphics.draw(image,dx,dy) end
  end
end

local function sunrise(self,game,t)
  local g=love.graphics
  local age=math.max(0,(t-224)*2)
  local pan=clamp(age/240)
  self.single=t<111 and 1 or 2
  for i=1,2 do
    if self:screen(game,i) then
      if t<111 then
        if i==1 then g.draw(self:image(4,14,0))
        else scroll(self:image(5,13,1,false,256,256),0,128) end
        self:fade(0,(t-30)/60)
      else
        if t>=224 then
          if i==1 then g.draw(self:image(6,15,0,true))
          else
            g.draw(self:image(7,18,1,true))
            scroll(self:image(7,17,1,false,256,256),0,-math.floor(pan*16))
            animate(self,24,0,age,128,96)
            scroll(self:image(7,16,1,false,256,256),0,-math.floor(pan*32))
            if t>=472 then animate(self,24,1,2*(t-472),128,96) end
          end
        end
        if i==2 and t<304 then
          g.setColor(1,1,1,clamp((304-t)/80))
          g.draw(self:image(5,13,1))
        end
        self:fade(1,(t-562)/65)
      end
    end
  end
end

local flowerTimes={1,8,16,24,28,32,34,38,42,48}
local function meadow(self,game,t)
  self.single=1
  local g=love.graphics
  local rise=math.floor(192*clamp((t-57)/5))
  local pan=math.floor(32*clamp((t-65)/90)+64*clamp((t-155)/7)+32*clamp((t-162)/66))
  local drop=math.floor(128*clamp((t-228)/10))
  for i=1,2 do
    if self:screen(game,i) then
      if i==1 then
        if t<63 then scroll(self:image(33,35,32,true,256,256),0,128*t) end
        scroll(self:image(33,37,32,false,512,512),pan,320-rise-drop)
        for j=0,5 do
          self:sprite(74,76,73,j,64+math.floor(j/3)*256-pan,-96+rise+drop)
        end
        scroll(self:image(33,38,32,false,256,256),pan,192-rise-math.min(drop,64))
      elseif t<66 then scroll(self:image(34,36,31,true,256,256),0,128*t) end
      for j,start in ipairs(flowerTimes) do
        if t>=start and t<start+30 then animate(self,78,(j-1)%4,t-start,128,i==1 and 192 or 0) end
      end
      self:fade(1,1-t/3)
      if i==2 then self:fade(0,(t-57)/8)
      elseif t>=238 then
        local radius=math.floor(164*clamp(1-(t-238)/8))
        g.setColor(1,1,1)
        for y=0,191 do
          local dx=math.sqrt(math.max(0,radius*radius-(y-96)^2))
          g.rectangle("fill",0,y,128-dx,1)
          g.rectangle("fill",128+dx,y,128-dx,1)
        end
      end
    end
  end
end

function Opening:draw(game,tick)
  if tick<fieldStart then sunrise(self,game,tick)
  elseif tick<townStart then meadow(self,game,tick-fieldStart)
  elseif tick<finaleStart then
    require("src.core.game4.title.OpeningTown").draw(self,game,tick-townStart)
  else
    require("src.core.game4.title.OpeningFinale").draw(self,game,tick-finaleStart)
  end
end

return Opening
