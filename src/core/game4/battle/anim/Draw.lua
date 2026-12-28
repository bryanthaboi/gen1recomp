-- Puts one tick of a move's pictures on the screen (see System.lua for what a
-- tick holds). Layers go from back to front as on the DS: the backdrop, two
-- backgrounds, the 3D picture with both sides and the particles, and sprites
-- of four ranks in between. All of it is drawn in DS pixels first, so that
-- turned and stretched pictures get the same edges.
local Particles=require("src.core.game4.battle.Particles")
local Pictures=require("src.core.game4.battle.anim.Pictures")
local Portrait=require("src.core.game4.battle.Portrait")
local Show=require("src.core.game4.battle.anim.Show")
local Draw={}
local floor,pi=math.floor,math.pi
local WIDTH,HEIGHT=256,192

-- fade: a colour and how much of it. tone: grey, or below 0 for none. mixing:
-- the share of this picture and of what lies behind it. area: 0 shown
-- everywhere, 1 only outside the window, 2 only inside, 3 nowhere.
local shader=[[
  uniform vec4 fade;
  uniform float tone;
  uniform float bright;
  uniform float blocks;
  uniform vec2 mixing;
  uniform vec4 box;
  uniform float area;
  uniform float cut;
  uniform Image mask;
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    if (blocks > 1.0) uv = (floor(uv*80.0/blocks)*blocks + 0.5)/80.0;
    vec4 pixel = Texel(tex,uv)*color;
    if (pixel.a <= 0.0) discard;
    if (area > 0.5) {
      bool inside = cut > 0.5 ? Texel(mask,px/vec2(256.0,192.0)).a > 0.5
        : px.x >= box.x && px.y >= box.y && px.x < box.z && px.y < box.w;
      if (area > 2.5 || inside == (area < 1.5)) discard;
    }
    if (tone >= 0.0) pixel.rgb = vec3(dot(pixel.rgb,vec3(76.0,151.0,29.0)/256.0)*tone);
    pixel.rgb = mix(mix(pixel.rgb,fade.rgb,fade.a),vec3(1.0),bright);
    return vec4(pixel.rgb*pixel.a*mixing.x, pixel.a*(1.0-mixing.y));
  }
]]

local function rgb(color) return color%32/31,floor(color/32)%32/31,floor(color/1024)%32/31 end

-- What the shader was last told, so that drawing is only split up when needed.
local Brush={}
Brush.__index=Brush
function Brush:set(name,...)
  local old,new=self.sent[name],{...}
  local same=old~=nil
  for i=1,#new do same=same and old[i]==new[i] end
  if same then return end
  self.sent[name]=new
  self.shader:send(name,#new>1 and new or new[1])
end
-- amount and color as in a palette fade, gray and tone for the colours alone.
function Brush:colors(amount,color,tone,bright)
  local r,g,b=rgb(color or 0)
  self:set("fade",r,g,b,(amount or 0)/16)
  self:set("tone",tone or -1)
  self:set("bright",bright or 0)
end
function Brush:layer(name)
  local window=self.window
  local inside,outside=window and window.hideIn and window.hideIn[name],window and window.hideOut and window.hideOut[name]
  self:set("area",inside and outside and 3 or inside and 1 or outside and 2 or 0)
end

local function bankColors(brush,bank,bright)
  brush:colors(bank.amount,bank.color,bank.gray and 1 or nil,bright)
end

-- A layer moves its picture by minus x and y. lines and rows give another x or
-- y for each line of the screen.
local function layer(g,quad,picture,bg)
  local w,h=picture.w,picture.h
  if not bg.lines and not bg.rows then
    if picture.wrap then
      quad:setViewport(bg.x%w,bg.y%h,WIDTH,HEIGHT,w,h)
      return g.draw(picture.image,quad)
    end
    for dx=-512,0,512 do
      for dy=-512,0,512 do g.draw(picture.image,dx+(-bg.x)%512,dy+(-bg.y)%512) end
    end
    return
  end
  for i=0,HEIGHT-1 do
    local x=bg.lines and bg.lines[i] or bg.x
    local y=i+(bg.rows and bg.rows[i] or bg.y)
    if picture.wrap then
      quad:setViewport(x%w,y%h,WIDTH,1,w,h)
      g.draw(picture.image,quad,0,i)
    elseif y%512<h then
      quad:setViewport(0,y%512,w,1,w,h)
      g.draw(picture.image,quad,(-x)%512,i)
      g.draw(picture.image,quad,(-x)%512-512,i)
    end
  end
end

-- The 3D engine turns about the middle plus a pivot. A turn about the other
-- axes only narrows a flat picture.
local function battler(g,kit,show,pic,brush,frame)
  if pic.vanished or pic.w==0 or pic.h==0 or pic.alpha<=0 then return end
  local image=Show.picture(show,pic.image,1)
  brush:colors(pic.fade,pic.color,nil,frame.brightAll and frame.bright/16 or 0)
  g.setColor(1,1,1,pic.alpha/31)
  local x,y=pic.x+pic.xo,pic.y+pic.yo-pic.shadowH
  if pic.cropped then
    if pic.cw<=0 or pic.ch<=0 then return end
    kit.quad:setViewport(pic.cx,pic.cy,pic.cw,pic.ch,80,80)
    return g.draw(image,kit.quad,x-40+pic.cx,y-40+pic.cy)
  end
  local full=2*pi/65536
  local sx=pic.w/256*math.cos(pic.ry*full)
  local sy=pic.h/256*math.cos(pic.rx*full)
  g.draw(image,x+pic.px,y+pic.py,pic.rz*full,sx,sy,40+pic.px,40+pic.py)
end
local function shadow(g,show,pic,brush,frame,number)
  local at=show.battlers[number]
  if at.back or pic.vanished or pic.cropped or show.hideShadows or type(pic.image)=="table" then return end
  local image=Portrait.shadow(show.cart,at.info.shadowSize)
  if not image then return end
  brush:colors(pic.fade,pic.color,nil,frame.brightAll and frame.bright/16 or 0)
  g.setColor(1,1,1,pic.alpha/31)
  g.draw(image,pic.x+pic.xo+at.info.shadowXOffset,86,0,pic.w/256,pic.h/256,32,8)
end

-- Rows of Spl.lua between two depths, in their own order.
local function particles(g,kit,show,frame,brush,near,far)
  brush:colors(0,0,nil,frame.brightAll and frame.bright/16 or 0)
  local transform=kit.transform
  for _,list in ipairs(frame.parts) do
    local id=list.path=="a/0/9/6" and 1000+list.id or list.path=="a/0/9/5" and 2000+list.id or list.id
    local set=Particles.bank(show.cart,id)
    for i=1,#list,14 do
      local depth=list[i+13]
      if depth>near and depth<=far then
        local tex=Particles.texture(g,set,list[i])
        if tex and list[i+9]>0 then
          local s,t=list[i+7],list[i+8]
          local key=s*64+t
          local w,h=tex.width*math.abs(s),tex.height*math.abs(t)
          local quad=tex.quads[key]
          if not quad then
            quad=g.newQuad(0,0,w,h,tex.width,tex.height)
            tex.quads[key]=quad
          end
          -- The half sides a and b go to the right and up.
          local ax,ay,bx,by=list[i+3],list[i+4],list[i+5],list[i+6]
          local x,y=list[i+1]-ax+bx,list[i+2]-ay+by
          if s<0 then x,y,ax,ay=x+2*ax,y+2*ay,-ax,-ay end
          if t<0 then x,y,bx,by=x-2*bx,y-2*by,-bx,-by end
          transform:setMatrix(2*ax/w,-2*bx/h,0,x, 2*ay/w,-2*by/h,0,y, 0,0,1,0, 0,0,0,1)
          g.setColor(list[i+10]/31,list[i+11]/31,list[i+12]/31,list[i+9]/31)
          g.draw(tex.image,quad,transform)
        end
      end
    end
  end
end

-- Lower is nearer. Particles without perspective have -1 and cover everything.
local depths={[0]=.5,.625,.5,.0976,0,.625}
local function solid(g,kit,show,frame,brush)
  brush:layer("battlers")
  brush:set("mixing",1,0)
  local order={}
  for number,pic in pairs(frame.pics) do
    local at=show.battlers[number]
    local depth=pic.place=="near" and -.5 or pic.place=="far" and 1 or depths[at.type]
    order[#order+1]={number=number,pic=pic,depth=depth}
  end
  table.sort(order,function(a,b) if a.depth~=b.depth then return a.depth>b.depth end return a.number>b.number end)
  for _,each in ipairs(order) do shadow(g,show,each.pic,brush,frame,each.number) end
  local far=math.huge
  for _,each in ipairs(order) do
    if each.depth<far then particles(g,kit,show,frame,brush,each.depth,far) far=each.depth end
    battler(g,kit,show,each.pic,brush,frame)
  end
  particles(g,kit,show,frame,brush,-math.huge,far)
  g.setColor(1,1,1)
end

-- Turns first and is then stretched, about a point beside its middle.
local function sprite(g,kit,show,held,s)
  local image,x,y
  if s.battler then image,x,y=Show.picture(show,s.image or s.battler,1),40,40
  else
    local cell=Pictures.cell(show.cart,held,s)
    if not cell then return end
    image,x,y=cell.image,cell.x,cell.y
  end
  local fx,fy=s.fx or 1,s.fy or 1
  if s.flipH and s.sx==1 and s.sy==1 and s.turn==0 then fx=-fx end
  if s.flipV and s.sx==1 and s.sy==1 and s.turn==0 then fy=-fy end
  local ox,oy=s.ox or 0,s.oy or 0
  g.push()
  g.translate(s.x+ox,s.y+oy)
  g.scale(s.sx,s.sy)
  g.rotate(s.turn*2*pi/65536)
  g.translate(-ox,-oy)
  g.draw(image,s.tx or 0,s.ty or 0,(s.turn2 or 0)*2*pi/65536,fx,fy,x,y)
  g.pop()
end
local function sprites(g,kit,show,held,frame,brush,rank,masks)
  brush:layer("obj")
  for _,s in ipairs(frame.sprites) do
    if s.bg==rank and (s.mode==2)==(masks or false) then
      local palette=s.palette
      brush:colors(palette.amount,palette.color,palette.tone and palette.tone/256,not masks and frame.bright/16 or 0)
      brush:set("blocks",(s.mosaic or 0)+1)
      if s.mode==1 then brush:set("mixing",frame.blend.eva/16,frame.blend.evb/16) else brush:set("mixing",1,0) end
      sprite(g,kit,show,held,s)
    end
  end
  brush:set("blocks",1)
end

local function background(g,kit,show,held,field,frame,brush,name)
  local bg=frame[name]
  if not bg.image or bg.shown==false then return end
  local picture,bank
  if bg.image=="battle" then
    picture,bank=Pictures.scenery(g,show.cart,held,field),frame.battle
    picture.wrap=true
  elseif bg.image.char then
    bank=bg.image.bank=="copy" and frame.copy or frame.move
    picture=Pictures.background(show.cart,held,bg.image,bank.cycle,field.row.palette)
    -- The second layer is taller than most of its pictures.
    picture.wrap=name=="bg3" or picture.w==512
  else
    local image=Show.picture(show,bg.image.pic or bg.image.battler,1)
    picture,bank={image=image,w=80,h=80},frame.copy
  end
  brush:layer(name)
  bankColors(brush,bank,frame.bright/16)
  local blend=frame.blend
  if name=="bg2" and blend.over then brush:set("mixing",blend.eva/16,blend.evb/16) else brush:set("mixing",1,0) end
  g.setColor(1,1,1)
  layer(g,kit.quad,picture,bg)
end

local kit
local function tools(g)
  if not kit then
    kit={canvas=g.newCanvas(WIDTH,HEIGHT,{dpiscale=1}),mask=g.newCanvas(WIDTH,HEIGHT,{dpiscale=1}),
      shader=g.newShader(shader),quad=g.newQuad(0,0,1,1,1,1),transform=love.math.newTransform()}
    kit.canvas:setFilter("nearest","nearest")
    kit.mask:setFilter("nearest","nearest")
  end
  return kit
end

-- field: the scenery of View.lua. held: a table that lives as long as the battle.
function Draw.frame(g,show,frame,field,held)
  local kit=tools(g)
  local brush=setmetatable({shader=kit.shader,sent={},window=frame.window},Brush)
  local window=frame.window
  g.push("all")
  g.reset()
  g.setShader(kit.shader)
  g.setBlendMode("alpha","premultiplied")
  brush:set("blocks",1)
  brush:set("cut",0)
  if window and window.obj then
    g.setCanvas(kit.mask)
    g.clear(0,0,0,0)
    brush.window=nil
    for rank=3,0,-1 do sprites(g,kit,show,held,frame,brush,rank,true) end
    brush.window=window
  end
  g.setCanvas(kit.canvas)
  if window then
    if window.obj then kit.shader:send("mask",kit.mask) brush:set("cut",1)
    else brush:set("box",window.x0,window.y0,window.x1,window.y1) end
  end
  local fill,bank,white=field.fill,frame.battle,frame.bright/16
  local color={rgb(bank.color or 0)}
  for i=1,3 do
    local c=fill[i]+(color[i]-fill[i])*(bank.amount or 0)/16
    color[i]=c+(1-c)*white
  end
  g.clear(color[1],color[2],color[3],1)
  for rank=3,0,-1 do
    if frame.bg3.priority==rank then background(g,kit,show,held,field,frame,brush,"bg3") end
    if frame.bg2.priority==rank then background(g,kit,show,held,field,frame,brush,"bg2") end
    if rank==1 then solid(g,kit,show,frame,brush) end
    sprites(g,kit,show,held,frame,brush,rank)
  end
  g.pop()
  g.setColor(1,1,1)
  g.push("all")
  g.setBlendMode("replace","premultiplied")
  g.draw(kit.canvas)
  g.pop()
end

-- Only the particles, over whatever is there: the sparkle of a shiny Pokémon
-- comes while others may still be missing from the field.
function Draw.sparkle(g,show,frame)
  local kit=tools(g)
  local brush=setmetatable({shader=kit.shader,sent={}},Brush)
  g.push("all")
  g.reset()
  g.setCanvas(kit.canvas)
  g.clear(0,0,0,0)
  g.setShader(kit.shader)
  g.setBlendMode("alpha","premultiplied")
  brush:set("blocks",1)
  brush:set("area",0)
  brush:set("mixing",1,0)
  particles(g,kit,show,frame,brush,-math.huge,math.huge)
  g.pop()
  g.push("all")
  g.setColor(1,1,1)
  g.setBlendMode("alpha","premultiplied")
  g.draw(kit.canvas)
  g.pop()
end
return Draw
