-- IntroMovie_Scene4/5. Times are 30 Hz scene ticks, while the sprite
-- sequences and VBlank scroll tasks advance twice per scene tick.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Particles = require("src.core.game4.battle.Particles")
local Spl = require("src.core.game4.battle.anim.Spl")
local Finale = {}
local floor = math.floor
local function truncate(v) return (math.modf(v)) end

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

-- src/intro_movie_scene_4.c:60
local starters={{85,51,2,{6,7,8}},{93,106,1,{3,4,5}},{89,152,2,{0,1,2}}}
local bank,member="a/0/5/9",4

local blend=[[
  uniform highp int pass;
  #ifdef VERTEX
  uniform float layer;
  vec4 position(mat4 tp, vec4 v) {
    vec4 clip=tp*v;
    clip.z=layer;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform Image strength;
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    vec4 texel=Texel(tex,uv);
    if (pass==3) return vec4(texel.rgb,Texel(strength,uv).r);
    float a=floor(((floor(texel.a*31.0+0.5)+1.0)*(floor(color.a*31.0+0.5)+1.0)-1.0)/32.0);
    if (a<0.5) discard;
    vec3 rgb=texel.rgb*color.rgb;
    if (pass==0) return vec4(rgb,1.0);
    if (pass==1) return vec4(rgb,(a+1.0)/32.0);
    return vec4(vec3((a+1.0)/32.0),1.0);
  }
  #endif
]]

local function simulate(movie,which,calcs)
  local p=movie.particles
  if not p or which<p.which or which==p.which and calcs<p.calcs then
    p={spl=Spl.new(movie.cart,bank,member,Spl.random(0)),which=0,calcs=0}
    movie.particles=p
  end
  while p.which<which do
    while #p.spl.emitters>0 do p.spl:update() end
    p.which,p.calcs=p.which+1,0
    for _,id in ipairs(starters[p.which][4]) do
      local m=p.spl:emit(id)
      m.x,m.y,m.z=m.res.x,m.res.y,m.res.z+64 -- src/intro_movie_scene_4.c:484
    end
  end
  while p.calcs<calcs do
    p.spl:update()
    p.calcs=p.calcs+1
  end
  return p.spl:list()
end

local function drawParticles(movie,list)
  if not list then return end
  local g=love.graphics
  local art=movie.particleArt
  if not art then
    art={set=Particles.decode(movie.cart:member(bank,member)),transform=love.math.newTransform(),
      shader=g.newShader(blend),colors=g.newCanvas(512,384,{dpiscale=1}),
      strength=g.newCanvas(512,384,{dpiscale=1})}
    art.colors:setFilter("nearest","nearest")
    art.strength:setFilter("nearest","nearest")
    movie.particleArt=art
  end
  local shader,count=art.shader,#list/Spl.FIELDS
  local function layers(i) shader:send("layer",(i-1)/Spl.FIELDS/(count+1)) end
  g.push("all")
  g.setShader(shader)
  g.setCanvas({art.colors,depth=true})
  g.clear(0,0,0,0,0,1)
  shader:send("pass",0)
  g.setBlendMode("replace","premultiplied")
  g.setDepthMode("less",true)
  Particles.show(g,art.set,list,art.transform,layers)
  shader:send("pass",1)
  g.setBlendMode("alpha","alphamultiply")
  g.setDepthMode("greater",false)
  Particles.show(g,art.set,list,art.transform,layers)
  g.setCanvas(art.strength)
  g.clear(0,0,0,1)
  shader:send("pass",2)
  g.setBlendMode("lighten","premultiplied")
  g.setDepthMode()
  Particles.show(g,art.set,list,art.transform)
  g.pop()
  g.push("all")
  g.setShader(shader)
  shader:send("pass",3)
  shader:send("layer",0)
  shader:send("strength",art.strength)
  g.draw(art.colors,0,0,0,0.5,0.5)
  g.pop()
end

local function slide(t,far) return floor(math.max(0,math.min(10,2*t))*far/10) end
local function band(movie,n,t)
  local g=love.graphics
  local shifting=t>=13 and t<50
  local dx=(192-slide(t-13,192)-slide(t-45,192))*(n==1 and 1 or -1)
  local function strip(image,x)
    movie.bandQuad=movie.bandQuad or g.newQuad(0,52,256,88,256,192)
    g.draw(image,movie.bandQuad,x,52)
  end
  g.setColor(1,1,1,1)
  strip(movie:image(54,54+n,53,true),0)
  if shifting then
    -- src/intro_movie_scene_4.c:141
    local from,to=slide(t-45,255),slide(t-13,255)
    if n==1 then from,to=255-to,255-from end
    g.push("all")
    g.setScissor(from*2,0,(to-from)*2,384)
    strip(movie:image(54,56+n,53,false),dx)
    if dx~=0 then strip(movie:image(54,56+n,53,false),dx-(dx>0 and 256 or -256)) end
    g.pop()
    if t>=14 then animate(movie,81,n-1,floor(t)-14) end
  end
end

local function wipe(top,bottom)
  local g=love.graphics
  g.setColor(0,0,0,1)
  if top>0 then g.rectangle("fill",0,0,256,top) end
  if bottom>0 then g.rectangle("fill",0,192-bottom,256,bottom) end
  g.setColor(1,1,1,1)
end

local function battle(movie,game,t)
  local tick=floor(t)
  local which=tick<106 and 1 or tick<152 and 2 or 3
  local pal,start,n=starters[which][1],starters[which][2],starters[which][3]
  movie.single=t<50 and 1 or n
  for screen=1,2 do
    if movie:screen(game,screen) then
      local g=love.graphics
      if not game.dualScreen and t<50 then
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
      if screen==n and tick>start then
        drawParticles(movie,simulate(movie,which,math.max(0,tick-start-2)))
        g.setColor(1,1,1,1)
        if tick-start-1<38 then animate(movie,pal,0,tick-start-1) end
      end
      local black=tick<201 and 96-floor(96*clamp(tick/10)) or floor(96*clamp((tick-201)/26))
      wipe(black,black)
    end
  end
end

-- src/intro_movie_scene_5.c:84
local function sky(movie,game,field)
  local g=love.graphics
  movie.single=2
  local t=floor(field/2)
  local scroll=truncate(64*clamp((field-80)/73))
  -- src/intro_movie_scene_5.c:79
  local far=movie.cart.version=="soulsilver" and -scroll or scroll
  for n=1,2 do
    if movie:screen(game,n) then
      g.setColor(1,1,1,1)
      local pal=n==1 and 39 or 31
      g.draw(movie:image(58+n,n==1 and 61 or 64,pal,true,256,512),0,far-160)
      g.draw(movie:image(58+n,n==1 and 63 or 62,pal,false,256,256),0,n==1 and far or scroll)
      if not game.dualScreen then
        -- Overlay the shooting star above Suicune on the same sky.
        g.draw(movie:image(59,63,39,false,256,256),0,far)
      end
      if n==1 then wipe(192-floor(192*clamp((t-19)/18)),0)
      else
        local black=96-floor(96*clamp((t+1)/18))
        wipe(black,black)
      end
      movie:fade(1,movie.level(t-60,50,0,16))
    end
  end
end

local skyStart=495
function Finale.draw(movie,game,field)
  local t=field/2
  if t<229 then battle(movie,game,t)
  elseif field<skyStart then
    movie.single=2
    for n=1,2 do
      if movie:screen(game,n) then
        love.graphics.clear(0,0,0,1,0,1)
        if n==2 and t>=231 and t<244 then animate(movie,81,2,floor(t)-231) end
      end
    end
  else sky(movie,game,field-skyStart) end
end

return Finale
