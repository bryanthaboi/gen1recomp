-- IntroMovie_Scene4/5. Times are 30 Hz scene ticks, while the sprite
-- sequences and VBlank scroll tasks advance twice per scene tick.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Finale = {duration=382}
local floor, sin, cos = math.floor, math.sin, math.cos

local function clamp(v) return math.min(1,math.max(0,v)) end

-- Each four-file group stores NCLR, NCGR, NANR, NCER in that order.
local function animate(movie,pal,seq,t)
  local banks=movie.finaleBanks
  if not banks then banks={};movie.finaleBanks=banks end
  if not banks[pal] then
    banks[pal]=assert(Animation.nanr(Art.member(movie.cart,"a/2/6/2",pal+2)))
  end
  local f=Animation.frame(banks[pal],seq,floor(t*2))
  movie:sprite(pal+1,pal+3,pal,f.index,128+f.translate_x,96+f.translate_y)
end

-- Approximate the three SPL emitters behind each starter with reusable
-- pixel textures. Keep them deterministic, independent of the game's RNG.
local function texture(size,pixel)
  local pixels={}
  for y=0,size-1 do
    for x=0,size-1 do
      local u,v=(2*x+1)/size-1,(2*y+1)/size-1
      local a=pixel(u,v,math.sqrt(u*u+v*v))
      pixels[#pixels+1]=string.char(255,255,255,math.floor(255*clamp(a)))
    end
  end
  local data=love.image.newImageData(size,size,"rgba8",table.concat(pixels))
  local image=love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  return image
end

local function particleArt(movie)
  if movie.finaleArt then return movie.finaleArt end
  local art={
    wind=texture(64,function(x,y,r)
      local angle=math.atan2(y,x)
      local streak=cos(4*angle+19*r)+cos(8*angle+36*r)
      return (0.62+0.22*streak)*clamp((1-r)*3)*clamp(4*r)
    end),
    spray=texture(96,function(x,y,r)
      local grain=(sin(x*1357+y*847)*457)%1
      local foam=cos(math.atan2(y,x)*7+12*r+sin(x*21)*sin(y*14))
      return (0.5+0.44*foam+0.33*grain)*clamp((1-r)*5)*clamp((r-0.18)*3)
    end),
    ember=texture(20,function(x,y,r)
      return clamp(1.3-r*1.6)+0.25*sin(x*17)*cos(y*29)*clamp((1-r)*3)
    end),
  }
  movie.finaleArt=art
  return art
end

local function spiral(art,t,water)
  local g=love.graphics
  local a=clamp(t/9)*clamp((30-t)/14)
  local radius=(water and 100 or 140)*clamp(t/10)
  local img=water and art.spray or art.wind
  local half=water and 48 or 32
  for i=0,2 do
    if water then g.setColor(0.17,0.68,1,a*0.53)
    else g.setColor(0.54,1,0.52,a*0.41) end
    local s=radius*(1+0.08*i)/half
    g.draw(img,128,96,t*(0.14+0.018*i)+i*1.7,s,s,half,half)
  end
  for i=1,28 do
    local age=t-i*0.54
    local opacity=clamp(age/5)*clamp((32-age)/8)
    local angle=2.4*i+age*0.11
    local r=age*(3+i%3)
    local x,y=floor(128+r*cos(angle)),floor(96+r*sin(angle)*0.82)
    if opacity>0 and water then
      if i%2==0 then
        local b=3+i%6
        g.setColor(0.55,0.94,1,opacity*0.3)
        g.circle("fill",x,y,b,12)
        g.setColor(1,1,1,0.8*opacity)
        g.rectangle("fill",x-2,y-b+1,3,2)
      end
      for j=1,18 do
        local q=r*2.7+j*3
        g.setColor(0.8,0.95,1,opacity*0.43)
        g.rectangle("fill",floor(128+q*cos(angle+j*0.17)),floor(96+q*sin(angle+j*0.17)),2,2)
      end
    elseif opacity>0 and i%2==0 then
      g.push()
      g.translate(x,y)
      g.rotate(angle+age*0.16)
      g.setColor(0.1,0.25,0.01,opacity)
      g.polygon("fill",-11,0,0,-5,10,0,1,5)
      g.setColor(0.3,0.62,0.05,opacity)
      g.polygon("fill",-9,0,0,-4,8,0,1,3)
      g.pop()
    elseif opacity>0 then
      g.setColor(0.2,1,0.1,opacity*0.8)
      g.draw(art.ember,x,y,0,1.3,1.3,10,10)
    end
  end
end

local function fire(art,t)
  local g=love.graphics
  for i=1,32 do
    local age=t-i%7
    local a=clamp(age/5)*clamp((36-age)/9)
    local angle=i*2.4
    local r=age*(2+i%4)
    g.setColor(1,0.42+i%3*0.16,0.12,a*0.73)
    if i%2==0 then
      g.draw(art.ember,128+cos(angle)*r,96+sin(angle)*r,0,0.65,0.65,10,10)
    else
      g.push()
      g.translate(128,96)
      g.rotate(angle)
      g.polygon("fill",r-14,0,r+16,-3,r*2+36,0,r+16,3)
      g.pop()
    end
  end
  for i=1,72 do
    local age=t-i*0.32
    local a=clamp(age)*clamp((14-age)/7)
    if a>0 then
      local x=128+sin(i*4.3)*34+sin(age*0.4+i)*6
      local y=120-8*age+cos(i*7)*16
      local scale=2.8-age*0.14
      g.setColor(1,0.38,0,0.68*a)
      g.draw(art.ember,x,y,0,scale,scale,10,10)
      g.setColor(1,0.82,0.05,0.72*a)
      g.draw(art.ember,x,y,0,scale*0.56,scale*0.7,10,10)
    end
  end
end

local function band(movie,n,t)
  local g=love.graphics
  local shifting=t>=16 and t<53
  local dx=(192-floor(192*clamp((t-16)/5))-floor(192*clamp((t-48)/5)))*(n==1 and 1 or -1)
  local function strip(image,x)
    movie.bandQuad=movie.bandQuad or g.newQuad(0,52,256,88,256,192)
    g.draw(image,movie.bandQuad,x,52)
  end
  g.setColor(1,1,1,1)
  strip(movie:image(54,54+n,53,true),0)
  if shifting then
    strip(movie:image(54,56+n,53,false),dx)
    animate(movie,81,n-1,math.max(0,t-17))
  end
end

local function wipe(top,bottom)
  local g=love.graphics
  g.setColor(0,0,0,1)
  if top>0 then g.rectangle("fill",0,0,256,top) end
  if bottom>0 then g.rectangle("fill",0,192-bottom,256,bottom) end
  g.setColor(1,1,1,1)
end

local function starters(movie,game,t)
  local n=t>=110 and t<156 and 1 or 2
  local pal=n==1 and 93 or t<110 and 85 or 89
  local age=t-(n==1 and 110 or t<110 and 55 or 156)
  movie.single=t<55 and 1 or n
  for screen=1,2 do
    if movie:screen(game,screen) then
      local g=love.graphics
      if not game.dualScreen and t<55 then
        -- Both trainer portraits fit one LCD at native resolution.
        g.push()
        g.translate(0,-48)
        band(movie,1,t)
        g.translate(0,96)
        band(movie,2,t)
        g.pop()
      else
        band(movie,screen,t)
      end
      if screen==n and age>=0 and age<48 then
        local art=particleArt(movie)
        if age>=2 then
          if pal==93 then fire(art,age+1) else spiral(art,age-1,pal==89) end
        end
        g.setColor(1,1,1,1)
        if age<38 then animate(movie,pal,0,age) end
      end
      local black=96-floor(96*clamp((t-3)/10)*clamp((230-t)/26))
      wipe(black,black)
    end
  end
end

local function sky(movie,game,t)
  local g=love.graphics
  movie.single=2
  -- The VBlank task commits the first scroll one field after setup.
  local scroll=floor(64*clamp((2*(t-290)-1)/73))
  for n=1,2 do
    if movie:screen(game,n) then
      g.setColor(1,1,1,1)
      local pal=n==1 and 39 or 31
      g.draw(movie:image(58+n,n==1 and 61 or 64,pal,true,256,512),0,scroll-160)
      g.draw(movie:image(58+n,n==1 and 63 or 62,pal,false,256,256),0,scroll)
      if not game.dualScreen then
        -- Overlay the shooting star above Suicune on the same sky.
        g.draw(movie:image(59,63,39,false,256,256),0,scroll)
      end
      if n==1 then wipe(192-floor(192*clamp((t-270)/18)),0)
      else
        local black=96-floor(96*clamp((t-250)/18))
        wipe(black,black)
      end
      movie:fade(1,floor(16*clamp((t-311.5)/50))/16)
    end
  end
end

function Finale.draw(movie,game,tick)
  local t=floor(tick)
  if t<230 then starters(movie,game,t)
  elseif t<250 then
    movie.single=2
    for n=1,2 do
      if movie:screen(game,n) then
        wipe(192,0)
        if n==2 and t>=233 and t<245 then animate(movie,81,2,t-233) end
      end
    end
  else sky(movie,game,t) end
end

return Finale
