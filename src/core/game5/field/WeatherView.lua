-- Overlay 21 draws the weather of the current zone in front of the map.
-- a/0/5/6 holds its sprites and layers, a/0/6/2 the light and the fog.
local Binary=require("src.import.gen5.Binary")
local Clock=require("src.core.game5.Clock")
local Kinds=require("src.core.game5.field.WeatherKinds")
local Weather=require("src.core.game5.field.Weather")
local View={archive="a/0/5/6",lights="a/0/6/2"}
View.__index=View
local floor,min,max=math.floor,math.min,math.max
local rate=1/30
-- Overlay 21 0x021a2454 allocates this many sprites.
local limit=32

-- ARM9 0x0209e054.
local members={[0]=65535,8,7,9,8,8,6,0,8,1,4,2,9}
local seasons={{5,10,17,20,0},{4,9,19,21,0},{6,10,17,20,0},{7,11,17,19,0}}
local function rgb(c) return {c%32,floor(c/32)%32,floor(c/1024)%32} end

-- ARM9 TIMEZONE_GetLight, on 15 records of 52 bytes.
function View.light(cart,path,member,season,date)
  local r=Binary.reader(cart:member(path,member))
  local now,at=date.hour*60+date.min,0
  for i=0,r.size-1,52 do
    if seasons[season][1+r.u16(i)]*60+r.s16(i+2)>now then at=i break end
  end
  return {light=rgb(r.u16(at+8)),diffuse=rgb(r.u16(at+40)),ambient=rgb(r.u16(at+42)),
    emission=rgb(r.u16(at+46)),fog=rgb(r.u16(at+48))}
end

local function shade(record,light,i)
  return min(1,(record.emission[i]+light[i]*(record.ambient[i]+record.diffuse[i])/31)/31)
end

-- Keep the rolls of the weather apart from the ones of encounters.
function View:rnd(n)
  self.seed=(self.seed*1103515245%2147483648+12345)%2147483648
  local r=floor(self.seed/32768)%65536
  return n>0 and floor(r*n/65536) or r
end

function View:cue(id,gain) self.audio:effect(id,1,gain) end
function View:loop(id) self.humming=id or self.kind.sound end
function View:show(i,on) self.layers[i].on=on end

function View:startFog() self:fogTo(self.kind.fog[3],self.kind.fog[4]) end
function View:fogTo(target,ticks)
  self.fog.from,self.fog.to,self.fog.at,self.fog.ticks=self.fog.offset,target,0,ticks
end

function View:setLight(ticks,goal,back,out)
  self.lamp={from=self.glow,to=goal,at=0,ticks=ticks,back=back,out=out}
end
function View:weatherLight(ticks) self:setLight(ticks,self.record.light) end
function View:fadeLight(color,ticks) self:setLight(ticks,color) end
function View:flash(color,ticks,out) self:setLight(ticks,color,self.record.light,out) end
function View:lit() return not self.lamp end

local function stepLight(self)
  local lamp=self.lamp
  if not lamp then return end
  lamp.at=lamp.at+1
  local t=min(1,lamp.at/lamp.ticks)
  local out={}
  for i=1,3 do out[i]=lamp.from[i]+(lamp.to[i]-lamp.from[i])*t end
  self.glow=out
  if t==1 then
    self.lamp=lamp.back and {from=out,to=lamp.back,at=0,ticks=lamp.out} or nil
  end
end

local function stepFog(self)
  local fog=self.fog
  if fog.to then
    fog.at=fog.at+1
    fog.offset=fog.from+floor((fog.to-fog.from)*min(1,fog.at/fog.ticks))
    if fog.at>=fog.ticks then fog.to=nil end
  end
end

-- Overlay 21 0x021a21c8.
local function spawn(self,count)
  for i=0,count-1 do
    if #self.list>=limit then return end
    local s={frame=0}
    if not self.kind.make(self,s,i,count) then self.list[#self.list+1]=s end
  end
end

-- Overlay 21 0x021a2ab8 changes the interval and the count in steps.
local function reached(value,target,delta)
  return delta==0 or delta<0 and value<=target or delta>0 and value>=target
end
local function ease(self)
  local q=self.flow
  if not q then return true end
  local slow,full=reached(q.interval,q.goal,q.step),reached(q.count,q.target,q.add)
  if slow and q.step~=0 then q.interval=q.goal end
  if full and q.add~=0 then q.count=q.target end
  q.timer=q.timer-1
  if q.timer<=0 then
    spawn(self,q.count)
    q.timer=q.interval
    if not slow then q.interval=q.interval+q.step end
    if not full then
      q.turn=q.turn+1
      if q.turn>=q.every then q.turn,q.count=0,q.count+q.add end
    end
  end
  return slow
end
local function flow(self)
  local q=self.flow
  if not q then return end
  q.timer=q.timer-1
  if q.timer<=0 then spawn(self,q.count); q.timer=q.interval end
end

local function move(self)
  local kept={}
  for _,s in ipairs(self.list) do
    if not self.kind.move(self,s) then kept[#kept+1]=s end
  end
  self.list=kept
end

local function settle(self)
  local kind=self.kind
  self.phase="main"
  if self.flow then
    self.flow.count,self.flow.interval,self.flow.timer=kind.main[1],kind.main[2],0
  end
  if kind.layers then self:show(1,true) end
end

-- Overlay 21 0x021a2254 moves the first sprites forward by turns.
local function warm(self)
  local kind=self.kind
  settle(self)
  self.settled=true
  self.fog.offset,self.glow=kind.fog[3],self.record.light
  if not kind.quiet then self:loop() end
  if kind.tick then kind.tick(self) end
  if not kind.warm then return end
  spawn(self,kind.warm[1])
  local kept,moves={},0
  for i,s in ipairs(self.list) do
    local gone
    for _=1,moves do
      gone=kind.move(self,s)
      if gone then break end
    end
    if not gone then kept[#kept+1]=s end
    if i>kind.warm[2] and (i-1)%kind.warm[2]==0 then moves=moves+kind.warm[3] end
  end
  self.list=kept
end

function View.start(g,id,instant)
  local kind=Kinds[id]
  if not kind then return end
  local date=Clock.date(g.player)
  local cart,season=g.field.cart,g.season or g.player.season or (date.month-1)%4+1
  local self=setmetatable({id=id,kind=kind,audio=g.audio,map=g.player.map,cart=cart,
    seed=floor(g.time*1000)%65536+1,list={},ticks=0,phase="in",season=season,layers={}},View)
  self.record=View.light(cart,View.lights,members[id],season,date)
  -- Area 2 of a/0/1/3 and the later outdoor areas use these members.
  self.clear=View.light(cart,"a/0/6/1",31+season,season,date)
  self.glow=self.clear.light
  self.fog={offset=kind.fog[2],slope=kind.fog[1]}
  for i in ipairs(kind.layers or {}) do self.layers[i]={x=0,y=0,sx=1,sy=1} end
  local q=kind.spawn
  if q then
    self.flow={count=q[1],interval=q[2],target=q[3],goal=q[4],step=q[5],every=q[6],add=q[7],timer=0,turn=0}
  end
  if instant then warm(self) end
  return self
end

function View:leave()
  if self.phase=="out" then return end
  local kind=self.kind
  self.phase,self.wait,self.humming="out",kind.leave[3],nil
  for _,layer in ipairs(self.layers) do layer.on=false end
  local q=self.flow
  if q then q.target,q.goal,q.step,q.add=0,kind.leave[1],kind.leave[2],-1 end
  if self.wait<=0 then self:clearUp() end
end
function View:clearUp()
  self.wait=nil
  self:fogTo(self.kind.fog[2],self.kind.fog[5])
  self:setLight(60,self.clear.light)
end

-- One 30 Hz tick. Returns true once the weather has gone.
function View:tick(dx,dy)
  local kind=self.kind
  for _,s in ipairs(self.list) do
    local unit=s.fine and 8 or 1
    s.x,s.y=s.x-dx*unit,s.y-dy*unit
  end
  if kind.tick then kind.tick(self) end
  local done
  if self.phase=="in" then
    local open=true
    if kind.enter then open=kind.enter(self)
    elseif self.ticks==kind.delay-1 then self:startFog(); self:weatherLight(60)
    elseif self.ticks==0 and kind.sound then self:loop() end
    if kind.sound and not kind.enter then self:loop() end
    if open and ease(self) and self.ticks>=(kind.delay or 0) and not self.fog.to then settle(self) end
  elseif self.phase=="main" then flow(self)
  else
    local eased=ease(self)
    if self.wait then
      self.wait=self.wait-1
      if self.wait<=0 then self:clearUp() end
    else done=eased and not self.fog.to and not self.lamp and #self.list==0 end
  end
  if kind.move then move(self) end
  if kind.scroll then kind.scroll(self,dx,dy) end
  stepFog(self)
  stepLight(self)
  self.ticks=self.ticks+1
  return done
end

local function silence(field,audio)
  if field.humming then audio:ambient(nil) end
  field.humming=nil
end

local function shown(g) return g.background=="field" and g.mode~="battle" end

function View.update(g,dt)
  local field=g.field
  if not field or not field.cart or not field.zone then return end
  if not shown(g) then
    field.weather,field.weatherMap=nil,nil
    return silence(field,g.audio)
  end
  local id=Weather.current(g)
  local now=field.weather
  local map=g.player.map
  local moved=field.weatherMap~=map
  local jumped=moved and not g.crossed
  field.weatherMap,g.crossed=map,nil
  if jumped then
    now=View.start(g,id,true)
    field.weather=now
  elseif not now then
    now=View.start(g,id,g.weather and g.weather.instant)
    field.weather=now
  elseif now.id~=id then
    if g.weather and g.weather.instant then
      now=View.start(g,id,true)
      field.weather=now
    else now:leave() end
  end
  if not now then return silence(field,g.audio) end
  now.time=(now.time or 0)+dt
  while now and now.time>=rate do
    now.time=now.time-rate
    local p,motion=g.player,g.motion
    local t=motion and motion.duration and 1-motion.elapsed/motion.duration or 0
    local x=floor((p.x+(motion and motion.x or 0)*t)*16)
    local y=floor((p.y+(motion and motion.y or 0)*t)*16)
    local dx,dy=0,0
    if now.scrollMap==p.map then dx,dy=x-now.scrollX,y-now.scrollY end
    now.scrollMap,now.scrollX,now.scrollY=p.map,x,y
    if now:tick(dx,dy) then now,field.weather=nil,nil end
  end
  local hum=now and now.humming
  if hum~=field.humming then
    if hum then g.audio:ambient(hum) else silence(field,g.audio) end
    field.humming=hum
  end
end

-- Fog and light of the map shader, or nil under a clear sky.
function View.shader(field,map)
  local now=field.weather
  if not now or field.weatherMap~=map then return end
  local tint,color={},{}
  for i=1,3 do
    tint[i]=shade(now.record,now.glow,i)/max(1/31,shade(now.clear,now.clear.light,i))
    color[i]=now.record.fog[i]/31
  end
  return {light=tint,color=color,offset=now.fog.offset,step=0x400/2^now.fog.slope}
end

local function art(self,field)
  local cache=field.weatherArt or {}
  field.weatherArt=cache
  if cache.id==self.id then return cache end
  cache={id=self.id,layers={},cells={}}
  field.weatherArt=cache
  local kind,cart=self.kind,self.cart
  if kind.sprites then
    local Art=require("src.core.game4.UiArt")
    local ids=kind.sprites
    local bank=assert(require("src.import.gen5.Animation").nanr(cart:member(View.archive,ids[4])))
    local sequences=bank.animations
    -- The storm keeps each path in its own animation.
    for i=1,24 do
      local frame=#sequences>1 and sequences[i] and sequences[i].frames[1]
        or #sequences==1 and sequences[1].frames[i]
      if not frame then break end
      cache.cells[i-1]=Art.cell(cart,View.archive,ids[1],ids[3],frame.cell_id,ids[2],nil,2)
    end
  end
  local Nitro=require("src.core.game4.Nitro")
  for i,id in ipairs(kind.layers or {}) do
    local set=Nitro.textures(cart:member(View.archive,id))
    local tex=set.textureByIndex[0]
    tex.clear=true
    local data=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,set.paletteByIndex[0]))
    local image=love.graphics.newImage(data)
    data:release()
    image:setFilter("nearest","nearest")
    image:setWrap("repeat","repeat")
    cache.layers[i]=image
  end
  return cache
end

function View.draw(field,map)
  local now=field.weather
  if not now or field.weatherMap~=map then return end
  local g=love.graphics
  local cache=art(now,field)
  g.push("all")
  g.setColor(1,1,1,1)
  for i,layer in ipairs(now.layers) do
    if layer.on then
      local image=cache.layers[i]
      local w,h=image:getDimensions()
      cache.quad=cache.quad or g.newQuad(0,0,256,192,w,h)
      cache.quad:setViewport(layer.x%w,layer.y%h,256*layer.sx,192*layer.sy,w,h)
      g.draw(image,cache.quad,0,0,0,1/layer.sx,1/layer.sy)
    end
  end
  for _,s in ipairs(now.list) do
    local cell=cache.cells[s.frame]
    local unit=s.fine and 8 or 1
    if cell then cell(floor(s.x/unit),floor(s.y/unit)) end
  end
  g.pop()
end

return View
