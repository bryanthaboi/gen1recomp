-- Geonet, the globe in the Global Terminal (geonet_globe_app.c). Players
-- register once where they live. It would also mark the homes of the people
-- they had met by wireless, who never come here. The globe is on the touch
-- screen and the questions are above it.
local Art=require("src.core.game4.UiArt")
local Binary=require("src.import.gen5.Binary")
local Font=require("src.core.game4.Font")
local Input=require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Model=require("src.core.game4.title.Model")
local Nitro=require("src.core.game4.Nitro")
local Preferences=require("src.core.game4.Preferences")
local Sound=require("src.core.game4.field.Sound")
local Geonet={}
Geonet.__index=Geonet
local path,places="a/1/2/3","a/0/9/8"
local texts,countries=186,798
local frame=1/60
local decide,zooming=1501,1497
local full=65536
local pause=coroutine.yield

-- ------- the places (location_gmm_dat.c)

-- By country: the file with the places of its regions, the bank with their
-- names and the order they are listed in. Row 0 lists the countries.
local function regions(cart)
  if cart.geonet then return cart.geonet end
  local base=0x106774
  local r=Binary.reader(cart:tableAt("arm9",base,18*12))
  local out={}
  for i=0,17 do
    local at=12*i
    -- The program itself is linked at 0x2000000.
    local ids=cart:tableAt("arm9",r.u32(at+4)-0x2000000,r.u32(at+8))
    out[r.u8(at)]={file=r.u8(at+1),bank=r.u16(at+2),order={ids:byte(1,-1)}}
  end
  cart.geonet=out
  return out
end

-- Where a place is, in turns of the globe by 1/65536.
local function where(cart,country,region)
  local row=region~=0 and regions(cart)[country]
  local r=Binary.reader(cart:member(places,row and row.file or 18))
  if row then return r.s16(4*region),r.s16(4*region+2) end
  return r.s16(6*country+2),r.s16(6*country+4)
end

function Geonet.valid(cart,home)
  if type(home)~="table" then return false end
  local all=regions(cart)
  local function listed(row,id)
    for _,known in ipairs(row.order) do if known==id then return true end end
  end
  if not listed(all[0],home.country) then return false end
  local row=all[home.country]
  return row and listed(row,home.region) or not row and home.region==0
end

local function text(self,bank,id,values) return self.game.dialogue:message(bank,id,values,true) or "" end

-- ------- messages and lists

local function touched(self)
  local touch=self.touch
  self.touch=nil
  return touch
end

local function confirmed(self) return self.key=="z" or self.key=="x" or touched(self)~=nil end

-- Prints at the player's speed. \r waits and clears, \f waits and scrolls.
local function say(self,id)
  local speed=TextSpeed(self.game.player.settings)
  local shown,from="",0
  for line,control in text(self,texts,id):gmatch("([^\r\f]*)([\r\f]?)") do
    self.message=shown..line
    self.shown=from
    while self.shown<#self.message do
      pause()
      self.shown=self.shown+frame*((Input:isDown("a") or Input:isDown("b")) and 180 or speed)
    end
    if control=="" then break end
    self.waiting=self.time
    repeat pause() until confirmed(self)
    self.waiting=nil
    if control=="\f" then
      shown=(self.message:match("([^\n]*)$") or "").."\n"
      from=#shown
    else shown,from="",0 end
    self.message=shown
  end
  pause()
end

-- ListMenu: the arrow stops in the middle and the rows go on under it.
local function step(list,down)
  local last=math.max(0,#list.items-list.rows)
  local middle=math.ceil(list.rows/2)
  if down then
    if list.row<(list.scroll==last and math.min(list.rows,#list.items) or middle+1) then list.row=list.row+1
    elseif list.scroll<last then list.scroll=list.scroll+1
    else return end
  elseif list.row>(list.scroll==0 and 1 or list.rows-middle) then list.row=list.row-1
  elseif list.scroll>0 then list.scroll=list.scroll-1
  else return end
  return true
end

-- The original takes any touch for A. Here a row can also be touched, at the
-- same height on the lower screen, and the space beside a long list turns it.
local function touchList(self,list,touch)
  local row=math.floor((touch.y-list.y)/16)+1
  if row>=1 and row<=math.min(list.rows,#list.items) and touch.x>=list.x and touch.x<list.x+list.width then
    list.row=row
    return "z"
  end
  if #list.items>list.rows then return row<1 and "left" or row>list.rows and "right" end
  return self.game.dualScreen and "z"
end

local function choose(self,list)
  list.row,list.scroll=1,0
  self.list=list
  while true do
    pause()
    local touch=touched(self)
    local key=touch and touchList(self,list,touch) or self.key
    if key=="z" or key=="x" then
      self.list=nil
      self.game:effect(Sound.select)
      return key=="z" and list.scroll+list.row or nil
    end
    local page=list.rows>3 and (key=="left" or key=="right")
    local moved
    for _=1,page and list.rows or 1 do
      if key=="up" or page and key=="left" then moved=step(list,false) or moved
      elseif key=="down" or page and key=="right" then moved=step(list,true) or moved end
    end
    if moved then self.game:effect(Sound.select) end
  end
end

local function agree(self)
  return choose(self,{x=200,y=104,width=48,rows=2,indent=8,
    items={text(self,texts,8),text(self,texts,9)}})==1
end

local function pick(self,bank,order)
  local items={}
  for i,id in ipairs(order) do items[i]=text(self,bank,id) end
  local index=choose(self,{x=24,y=16,width=208,rows=7,indent=12,items=items})
  return index and order[index]
end

local function names(self,country,region)
  local row=regions(self.game.cart)[country]
  return text(self,countries,country),region~=0 and row and text(self,row.bank,region) or nil
end

-- ------- the globe

local function near(self)
  local home=self.home
  if not home then return end
  local dy=(self.y-home.y+full/2)%full-full/2
  return math.abs(self.x-home.x)<128 and math.abs(dy)<128
end

local function name(self,on)
  self.named=on and near(self) or false
  self.shown=math.huge
  if self.named then
    local country,region=names(self,self.home.country,self.home.region)
    self.message=country..(region and "\n"..region or "")
    self.x,self.y=self.home.x,self.home.y
  else self.message=text(self,texts,15) end
end

local function zoom(self)
  if self.close then
    if self.distance>88 then self.distance,self.size=self.distance-8,self.size-1/32
    else self.distance=80; return true end
  elseif self.distance<288 then self.distance,self.size=self.distance+8,self.size+1/32
  else self.distance=296; return true end
end

local function holding(self)
  local mouse=require("src.core.ds.Companion").mouse()
  if self.stylus then return self.stylus() end -- for tests
  if not (mouse and mouse.isDown(1)) then return end
  local x,y=mouse.getPosition()
  x,y=Preferences.touch(x,y,self.game.dualScreen)
  if x then return math.floor(x/2),math.floor(y/2) end
end

-- What the stylus does: the two buttons, a short tap or pulling the globe.
local function stylus(self)
  local touch,drag=touched(self),self.drag
  if touch then
    if touch.y>=160 and touch.y<=184 then
      if touch.x>=192 then return "x" elseif touch.x<=64 then return "escape" end
    end
    drag={x=math.floor(touch.x),y=math.floor(touch.y),left=4,dx=0,dy=0}
    self.drag=drag
  end
  if not drag then return end
  local x,y=holding(self)
  if not x then
    self.drag=nil
    return drag.left>0 and drag.dx<4 and drag.dy<4 and "z" or nil
  end
  drag.left=math.max(0,drag.left-1)
  local function pulled(by,back,on)
    -- One pixel is lost on the way back, as in the original.
    if by<0 then return back,(-by-1)%64 elseif by>0 then return on,by%64 end
    return nil,0
  end
  drag.h,drag.dx=pulled(x-drag.x,"right","left")
  drag.v,drag.dy=pulled(y-drag.y,"down","up")
  drag.x,drag.y=x,y
end

local function turn(self)
  local drag=self.drag or {dx=0,dy=0}
  local dx,dy=self.close and 32 or 0x200,self.close and 32 or 0x200
  if drag.dx~=0 or drag.dy~=0 then
    local by=self.close and 10 or 85
    dx,dy=drag.dx*by,drag.dy*by
  end
  local moved
  local function held(key) moved=Input:isDown(key) or drag.h==key or drag.v==key; return moved end
  local any
  if held("left") then self.y=self.y+dx; any=true end
  if held("right") then self.y=self.y-dx; any=true end
  if held("up") then self.x=math.min(0x3E00,self.x+dy); any=true end
  if held("down") then self.x=math.max(-0x3E00,self.x-dy); any=true end
  self.y=(self.y+full/2)%full-full/2
  return any
end

local function globe(self)
  local home=self.game.player.geonet
  self.x,self.y,self.size,self.distance,self.close=0x1A40,0x7C00,1,296,false
  self.home=nil
  if home then
    local x,y=where(self.game.cart,home.country,home.region)
    self.home={x=x,y=y,country=home.country,region=home.region}
    self.x,self.y=x,y
  end
  name(self,false)
  self.globe,self.fresh=true,true
  while true do
    pause()
    local key=stylus(self) or self.key
    if key=="x" then break end
    if key=="escape" and not self.named then
      name(self,true)
      if self.named then self.game:effect(decide) end
    elseif self.named and (key=="escape" or key=="z") then name(self,false)
    elseif key=="z" then
      if self.named then name(self,false) end
      self.close,self.fresh=not self.close,nil
      self.game:effect(zooming)
      repeat pause() until zoom(self)
    elseif turn(self) then
      self.fresh=nil
      if self.named then name(self,false) end
    end
  end
  self.game:effect(decide)
  self.globe,self.named,self.message,self.drag=nil,nil,"",nil
end

-- ------- the visit

-- Answers true once the player has registered.
local function register(self)
  say(self,2)
  if not agree(self) then return end
  local cart=self.game.cart
  local all=regions(cart)
  local country,region
  repeat
    say(self,3)
    country=pick(self,countries,all[0].order)
    if not country then return end
    region=0
    if all[country] then
      say(self,4)
      region=pick(self,all[country].bank,all[country].order)
    end
  until region
  self.place={names(self,country,region)}
  say(self,5)
  local sure=agree(self)
  self.place=nil
  if sure then
    self.game.player.geonet={country=country,region=region}
    return true
  end
end

local function fade(self,out)
  for i=0,6 do
    self.dark=(out and i or 6-i)/6
    pause()
  end
end

local function visit(self)
  local p=self.game.player
  if p.geonet and not Geonet.valid(self.game.cart,p.geonet) then p.geonet=nil end
  fade(self,false)
  say(self,0)
  if p.geonet then globe(self) else
    while true do
      say(self,1)
      local choice=choose(self,{x=152,y=88,width=96,rows=3,indent=12,
        items={text(self,texts,10),text(self,texts,11),text(self,texts,12)}})
      if choice==1 then globe(self)
      elseif choice==2 then
        if register(self) then globe(self); break end
      else break end
    end
  end
  fade(self,true)
end

function Geonet.open(game,done)
  local self=setmetatable({game=game,time=0,late=0,dark=1,message="",shown=0},Geonet)
  self.run=coroutine.wrap(function()
    pause()
    visit(self)
    self.run=nil
    game.menu=nil
    done()
  end)
  self.run()
  game.fieldPanel=true
  game.menu=self
  return self
end

function Geonet:keypressed(key) self.key=key end
function Geonet:mousepressed(x,y) self.touch={x=x/2,y=y/2} end
function Geonet:update(dt)
  self.late=self.late+dt
  while self.late+1e-8>=frame and self.run do
    self.late=self.late-frame
    self.time=self.time+frame
    self.run()
    self.key,self.touch=nil,nil
  end
end

-- ------- drawing

local shader=[[
  #ifdef VERTEX
  #if __VERSION__ >= 300
  layout(location = 4)
  #endif
  attribute vec3 VertexNormal;
  uniform vec3 row0;
  uniform vec3 row1;
  uniform vec3 row2;
  uniform vec3 size;
  uniform vec2 lens; // distance and focal length
  uniform vec3 diffuse;
  uniform vec3 ambient;
  vec4 position(mat4 tp, vec4 v) {
    vec3 p=v.xyz*size;
    float d=lens.x-dot(row2,p);
    vec2 screen=vec2(dot(row0,p),-dot(row1,p));
    // One white light from the viewer.
    VaryingColor=vec4(min(vec3(1.0),ambient+diffuse*max(0.0,dot(row2,VertexNormal))),1.0);
    vec4 clip=tp*vec4(vec2(128.0,96.0)*d+screen*lens.y,0.0,d);
    clip.z=d-16.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  vec4 effect(vec4 color,Image tex,vec2 uv,vec2 px) {
    vec4 pixel=Texel(tex,uv)*color;
    if (pixel.a<0.5) discard;
    return pixel;
  }
  #endif
]]
local layout={{"VertexPosition","float",3},{"VertexTexCoord","float",2},{"VertexColor","float",4},
  {"VertexNormal","float",3}}

local function model(cart,id)
  local bytes=cart:member(path,id)
  local set=Nitro.textures(bytes)
  local part=Model.new(bytes):skin()[1]
  local vertices={}
  for i,v in ipairs(part.vertices) do vertices[i]={unpack(v,1,12)} end
  local tex=set.textures[part.texture]
  local data=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,set.palettes[part.palette]))
  local image=love.graphics.newImage(data)
  data:release()
  image:setFilter("nearest","nearest")
  image:setWrap("repeat","repeat")
  local mesh=love.graphics.newMesh(layout,vertices,"triangles","static")
  mesh:setTexture(image)
  return {mesh=mesh,diffuse=part.diffuse,ambient=part.ambient}
end

-- a times b, each three rows for column vectors.
local function times(a,b)
  local out={}
  for i=0,2 do for j=1,3 do
    out[3*i+j]=a[3*i+1]*b[j]+a[3*i+2]*b[3+j]+a[3*i+3]*b[6+j]
  end end
  return out
end
local function angle(value) local a=value*2*math.pi/full; return math.sin(a),math.cos(a) end
local function aboutX(value) local s,c=angle(value); return {1,0,0, 0,c,-s, 0,s,c} end
local function aboutY(value) local s,c=angle(value); return {c,0,s, 0,1,0, -s,0,c} end
local quarter={0,-1,0, 1,0,0, 0,0,1}

local function drawGlobe(self)
  local g=love.graphics
  if not self.models then
    self.shader=g.newShader(shader)
    self.models={globe=model(self.game.cart,0),home=model(self.game.cart,1),cursor=model(self.game.cart,2)}
  end
  g.push("all")
  g.setShader(self.shader)
  g.setDepthMode("lequal",true)
  g.setColor(1,1,1)
  self.shader:send("lens",{self.distance,96/math.tan(0x5C1*2*math.pi/full)})
  local function put(part,m,size)
    for i=0,2 do self.shader:send("row"..i,{m[3*i+1],m[3*i+2],m[3*i+3]}) end
    self.shader:send("size",{size,size,1})
    self.shader:send("diffuse",part.diffuse)
    self.shader:send("ambient",part.ambient)
    g.draw(part.mesh)
  end
  local turned=times(aboutX(self.x),aboutY(self.y))
  put(self.models.globe,turned,1)
  put(self.models.cursor,{1,0,0, 0,1,0, 0,0,1},self.size)
  local home=self.home
  if home then put(self.models.home,times(turned,times(quarter,times(aboutX(-home.y),aboutY(home.x)))),self.size) end
  g.pop()
end

local label={color={1,1,1},shadow={7/31,7/31,7/31}}
local function lower(self)
  local g,hud=love.graphics,self.game.hud
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  g.draw(self.back)
  if not self.globe then return end
  drawGlobe(self)
  self.bold=self.bold or Font.new(self.game.cart,4)
  local function button(x,id)
    hud:window(x,168,48,16)
    self.bold:draw(text(self,texts,id),x,168,label)
  end
  button(200,16)
  if near(self) then button(8,13) end
end

local function message(self)
  local hud=self.game.hud
  hud.frameId=self.game.player.settings and self.game.player.settings[6] or 0
  local count=math.min(#self.message,math.floor(self.shown))
  while count>0 and (self.message:byte(count+1) or 0)>=128 and self.message:byte(count+1)<192 do count=count-1 end
  hud:message(self.message:sub(1,count))
  if self.waiting then hud:arrow(self.time-self.waiting,hud.frameId) end
end

local function upper(self)
  local g,hud=love.graphics,self.game.hud
  g.setColor(19/31,26/31,17/31)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  g.draw(self.back)
  message(self)
  local place=self.place
  if self.globe and self.home then
    local country,region=names(self,self.home.country,self.home.region)
    place={text(self,texts,14,{country,region or ""})}
  end
  if place then
    hud:window(16,8,216,48)
    for i=1,2 do if place[i] then hud.regular:draw(place[i],16,16*i-8) end end
  end
  local list=self.list
  if list then
    hud:window(list.x,list.y,list.width,16*list.rows)
    for i=1,math.min(list.rows,#list.items) do
      hud.regular:draw(list.items[list.scroll+i],list.x+list.indent,list.y+16*i-16)
    end
    hud.regular:draw("‣",list.x,list.y+16*list.row-16)
  end
end

local function veil(self)
  if self.dark>0 then
    love.graphics.setColor(0,0,0,self.dark)
    love.graphics.rectangle("fill",0,0,256,192)
  end
end

function Geonet:draw()
  local game=self.game
  self.back=self.back or Art.screen(game.cart,path,5,7,6)
  if game.dualScreen then
    lower(self)
    veil(self)
    game:screen(1)
    upper(self)
  elseif self.globe then
    lower(self)
    -- One screen shows the words over the top of the globe, and only while
    -- they are needed.
    if self.named or self.fresh then
      love.graphics.push()
      love.graphics.translate(0,-144)
      message(self)
      love.graphics.pop()
    end
  else upper(self) end
  veil(self)
end

return Geonet
