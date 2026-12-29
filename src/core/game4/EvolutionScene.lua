-- The evolution scene (evolution_scene.c). It runs as a coroutine that yields
-- once per 30 Hz update, in the order of the original state machine. While it
-- plays it stands in for the battle, which has priority over every menu.
local Art = require("src.core.game4.UiArt")
local Evolution = require("src.core.game4.Evolution")
local Font = require("src.core.game4.Font")
local Forms = require("src.core.game4.Forms")
local Input = require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Panels = require("src.core.game4.battle.Panels")
local Particles = require("src.core.game4.battle.Particles")
local Portrait = require("src.core.game4.battle.Portrait")
local Shiny = require("src.core.game4.battle.Shiny")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Spl = require("src.core.game4.battle.anim.Spl")
local Widgets = require("src.core.game4.battle.Widgets")
local Sound = require("src.core.game4.field.Sound")
local DSHooks = require("src.mods.DSHooks")
local Scene = {}
Scene.__index = Scene

local rate, white = 30, 0x7fff
local yield, floor, max, min = coroutine.yield, math.floor, math.max, math.min
local path, lights, buttons = "a/1/1/5", "a/1/1/9", "a/2/3/7"
local music, congratulations, levelUp = 1011, 1188, 1184
local LIGHT, SWING, FLASH, REVEAL, POOF = 1528, 1529, 1530, 1531, 1510

local function wait(ticks) for _=1,ticks do yield() end end
local function playing(audio,name) return audio and audio[name] and audio[name](audio) end

-- ------- colours that fade

-- Backgrounds change by two sixteenths, pictures by one, every so many ticks.
local function fade(self,name,from,to,every,step)
  self.fades[name]={from=from,to=to,every=every,step=step or 2,at=self.tick}
end
local function shade(self,name)
  local f=self.fades[name]
  if not f then return 0,true end
  local moved=min(math.abs(f.to-f.from),floor((self.tick-f.at)/f.every)*f.step)
  return f.from<f.to and f.from+moved or f.from-moved,moved==math.abs(f.to-f.from)
end
local function faded(self,name)
  while not select(2,shade(self,name)) do yield() end
end

-- ------- text

-- A message that ends in a line break of the printer waits for a button.
-- stops are places where the printer waits: {characters, ticks, effect}.
local function say(self,id,values,how)
  how=how or {}
  local text=self.game.dialogue:message(197,id,values,true) or ""
  self.text,self.shown,self.fast=text:gsub("[\r\f]",""),0,nil
  local stops,at=how.stops or {},1
  if how.before then self:fanfare(how.before) end
  while self.shown<#self.text do
    yield()
    local settings=self.p.settings
    local speed=TextSpeed(settings)
    if self.fast or Input.state and (Input:isDown("a") or Input:isDown("b")) then speed=60 end
    self.shown=self.shown+speed/rate
    local stop=stops[at]
    if stop and self.shown>=stop[1] then
      self.shown=stop[1]
      wait(stop[2])
      if stop[3] then Sound.effect(self.game,stop[3]) end
      at=at+1
    end
  end
  if how.after then self:fanfare(how.after) end
  while playing(self.game.audio,"fanfarePlaying") do yield() end
  if text:find("[\r\f]") then
    self.arrow,self.key=self.tick,nil
    while self.key~="z" and self.key~="x" do yield() end
    self.arrow=nil
    Sound.effect(self.game,Sound.select)
  end
end

function Scene:fanfare(id)
  local audio=self.game.audio
  if audio and audio.fanfare then audio:fanfare(id) end
end

local function name(self) return self.record.nickname or self.game.dialogue:message(237,self.named) end

-- ------- the pictures

local function greet(self,which)
  local species=which=="old" and self.species or self.target
  self.moving,self.movedAt=which,self.tick
  Sound.cry(self.game,{species=species,form=self.record.form})
  return math.ceil(Portrait.timing(self.game.cart,species,false).duration*rate)
end
local function greeted(self,ticks)
  while playing(self.game.audio,"cryPlaying") or self.tick-self.movedAt<ticks do yield() end
end

local function emit(self,...)
  for _,id in ipairs({...}) do
    local m=self.lights:emit(id)
    if m then m.y=0x560+m.res.y end
  end
end

-- The two pictures take turns, faster each time. 256 is their full size.
local function swing(self)
  if not self.swing then return end
  local step=self.shrinks and -self.step or self.step
  self.old,self.new=self.old+step,self.new-step
  if self.shrinks and self.old<=0 then self.shrinks=false
  elseif not self.shrinks and self.new<=0 then
    self.shrinks=true
    self.step=min(64,self.step*2)
  end
end

-- ------- a new move

local function ask(self,top,bottom,values)
  self.menu={self.game.dialogue:message(197,top,values),self.game.dialogue:message(197,bottom,values)}
  self.choice,self.pressed=1,nil
  while not self.pressed do yield() end
  wait(14)
  local yes=self.choice==1
  self.menu=nil
  return yes
end

local function pick(self,move)
  fade(self,"black",0,16,2)
  faded(self,"black")
  local slot
  self.closing=nil
  self.panel=Panels.new(self.game.cart,self.record,"learn",function(i)
    if not self.closing then slot,self.closing=i,true end
  end,self)
  self.panel.newMove=Rules.move(self.game.cart,move,{})
  self.panel.owner=self.game.player
  fade(self,"black",16,0,2)
  while not self.closing do yield() end
  fade(self,"black",0,16,2)
  faded(self,"black")
  self.panel=nil
  fade(self,"black",16,0,2)
  faded(self,"black")
  return slot
end

local function learn(self,id)
  local cart,record,text=self.game.cart,self.record,self.game.dialogue
  local move=text:message(750,id)
  local values={name(self),move}
  if #record.moves<4 then
    Rules.learn(record.moves,id)
    DSHooks.learned(self.game,record,id)
    Roster.store(record,Roster.mon(cart,record))
    say(self,4,values,{after=levelUp})
    return wait(30)
  end
  while true do
    say(self,1193,values)
    wait(30)
    say(self,1194,values)
    wait(30)
    say(self,1195)
    local slot=ask(self,1181,1182) and pick(self,id)
    local old=slot and record.moves[slot]
    if old and Roster.replace(cart,record,slot,id) then
      say(self,1199,nil,{stops={{3,10},{9,10},{13,10},{17,10,POOF}}})
      wait(30)
      say(self,1200,{values[1],text:message(750,old)})
      wait(30)
      say(self,1201)
      wait(30)
      say(self,1202,values,{after=levelUp})
      return wait(30)
    end
    say(self,1197,move)
    if ask(self,1186,1187,move) then
      say(self,1198,values)
      return wait(30)
    end
  end
end

-- ------- the scene

local function cancelled(self)
  fade(self,"white",0,16,1)
  faded(self,"white")
  self.swing,self.old,self.new=nil,256,0
  self.lights,self.parts,self.top=nil,nil,0
  fade(self,"white",16,0,1)
  fade(self,"pale",16,0,1,1)
  if self.game.audio.stopMusic then self.game.audio:stopMusic() end
  faded(self,"white")
  greeted(self,greet(self,"old"))
  say(self,919,name(self))
  wait(20)
  fade(self,"black",0,16,2)
  faded(self,"black")
  return false
end

local function run(self)
  local game,p,record=self.game,self.p,self.record
  local cart,audio=game.cart,game.audio
  if audio.ambient then audio:ambient(nil) end
  fade(self,"black",16,0,2)
  wait(2)
  faded(self,"black")
  if self.opts.battle then say(self,916) end
  local ticks=greet(self,"old")
  say(self,self.opts.battle and 917 or 915,name(self))
  greeted(self,ticks)
  audio:play(music,true)
  wait(20)
  self.lights=Spl.new(cart,lights,0,Spl.random(self.seed))
  emit(self,0)
  fade(self,"pale",0,16,5,1)
  Sound.effect(game,LIGHT)
  for _=1,40 do
    yield()
    self.top=min(40,self.top+2)
  end
  emit(self,1,2,7,8,9,11)
  Sound.effect(game,SWING)
  self.swing,self.shrinks,self.step=true,true,8
  self.key=nil
  yield()
  while #self.lights.emitters>0 do
    if self.opts.cancel and self.key=="x" then return cancelled(self) end
    yield()
  end
  emit(self,3,4,5,6,10)
  fade(self,"white",0,16,3)
  self.swing,self.old,self.new=nil,0,256
  Sound.effect(game,FLASH)
  local left=8
  while left>0 do
    yield()
    self.top=max(0,self.top-2)
    if select(2,shade(self,"white")) then left=left-1 end
  end
  emit(self,12)
  fade(self,"white",16,0,5)
  fade(self,"pale",16,0,4,1)
  Sound.effect(game,REVEAL)
  yield()
  while #self.lights.emitters>0 or not select(2,shade(self,"white")) do yield() end
  greeted(self,greet(self,"new"))
  local from=record.species
  Evolution.change(cart,p,record,self.target)
  say(self,918,{name(self),game.dialogue:message(237,self.target)},{before=congratulations})
  wait(40)
  Evolution.register(p,self.target,record)
  DSHooks.evolved(game,record,from,Evolution.trigger(self.method))
  self.named=self.target
  for _,id in ipairs(Roster.newMoves(cart,record)) do learn(self,id) end
  fade(self,"black",0,16,2)
  faded(self,"black")
  Evolution.after(cart,p,record,self.method)
  Roster.sync(p)
  return true
end

function Scene.new(game,record,target,method,opts,done)
  return setmetatable({game=game,p=game.player,record=record,species=record.species,named=record.species,
    target=target,method=method,opts=opts,done=done,tick=0,time=0,old=256,new=0,top=0,fades={},
    seed=math.random(0,2^31-1),text="",shown=0,evolution=true,hud=game.hud,audio=game.audio,player=game.player,
    shiny=Shiny.of(game.player,record),thread=coroutine.create(run)},Scene)
end

function Scene:update(dt)
  if not self.thread then return end
  self.time=self.time+dt
  if self.panel then self.panel:update(dt) end
  while self.thread and (self.tick+1)/rate<=self.time+1e-6 do
    self.tick=self.tick+1
    swing(self)
    local ok,evolved=coroutine.resume(self.thread,self)
    if not ok then error(debug.traceback(self.thread,evolved),0) end
    self.key=nil
    if coroutine.status(self.thread)=="dead" then
      self.thread=nil
      return self.done(evolved)
    end
    -- The picture shows the lights as they were before they move on.
    if self.lights then
      self.parts=self.lights:list()
      self.lights:update()
    end
  end
end

-- ------- buttons and touch

local function choose(self,choice)
  self.choice,self.pressed=choice,self.tick
  Sound.effect(self.game,Sound.select)
end

local directions={up=1,w=1,down=2,s=2}
function Scene:keypressed(key)
  if self.panel then return not self.closing and self.panel:keypressed(key) end
  if key=="return" or key=="space" then key="z" elseif key=="escape" or key=="backspace" then key="x" end
  if self.menu then
    if self.pressed then return end
    if key=="z" then choose(self,self.choice)
    elseif key=="x" then choose(self,2)
    elseif directions[key] and directions[key]~=self.choice then
      self.choice=directions[key]
      Sound.effect(self.game,Sound.select)
    end
  elseif key=="z" or key=="x" then self.key,self.fast=key,true end
end

function Scene:mousepressed(x,y)
  if self.panel then return not self.closing and self.panel:mousepressed(x,y,1) end
  x,y=x/2,y/2
  if not self.menu then
    -- A touch moves the text on but can't stop an evolution.
    self.key,self.fast="z",true
  elseif not self.pressed and x>=3 and x<=251 then
    if y>=50 and y<=92 then choose(self,1) elseif y>=99 and y<=140 then choose(self,2) end
  end
end

-- ------- drawing

local shader=[[
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    vec4 pixel=Texel(tex,uv);
    if (pixel.a<=0.0) discard;
    return pixel*color;
  }
]]

-- The palette of the ground keeps only the banks it uses, so the size in its
-- header is larger than the data that follows it.
local function colors(cart,id)
  local data=Art.member(cart,path,id)
  local size=data:byte(21)+data:byte(22)*256-24
  return data:sub(1,32)..string.char(size%256,floor(size/256)).."\0\0"..data:sub(37)
end

local function load(self)
  local cart=self.game.cart
  local ink=Widgets.colors(cart,"a/0/1/6",9)
  self.art={ground=Art.screen(cart,path,0,1,colors(cart,8),{opaque=true}),
    lower=Art.screen(cart,buttons,16,17,0,{opaque=true}),panel=Art.screen(cart,buttons,1,10,0),
    cursor={[0]=Art.cell(cart,buttons,12,13,0,11),Art.cell(cart,buttons,12,13,1,11)},
    font=Font.new(cart,4),ink={color=ink[1],shadow=ink[2]},transform=love.math.newTransform(),
    shader=love.graphics.newShader(shader)}
end

local function cover(g,r,alpha)
  if alpha<=0 then return end
  g.setColor(r,r,r,alpha)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

local function picture(self,g,which,species,size)
  if size<=0 then return end
  local cart,female=self.game.cart,self.record.gender==1
  local pale=shade(self,"pale")
  local pose=self.moving==which and Portrait.pose(cart,species,false,(self.tick-self.movedAt)/rate)
    or {frame=1,x=0,y=0,sx=1,sy=1,rotation=0}
  if pale>0 then pose={frame=1,x=0,y=0,sx=1,sy=1,rotation=0,fade=pale,color=white} end
  local scale=size/256
  g.draw(Portrait.get(cart,Forms.look(species,self.record.form),false,pose,female,self.shiny,"evolution",self.record),floor(128+pose.x*scale+.5),floor(80+pose.y*scale+.5),
    pose.rotation,pose.sx*scale,pose.sy*scale,40,40)
end

local function drawLights(self,g)
  local list,transform=self.parts,self.art.transform
  if not list then return end
  self.set=self.set or Particles.decode(self.game.cart:member(lights,0))
  for i=1,#list,Spl.FIELDS do
    local tex=Particles.texture(g,self.set,list[i])
    if tex and list[i+9]>0 then
      local s,t=list[i+7],list[i+8]
      local w,h=tex.width*math.abs(s),tex.height*math.abs(t)
      local quad=tex.quads[s*64+t]
      if not quad then
        quad=g.newQuad(0,0,w,h,tex.width,tex.height)
        tex.quads[s*64+t]=quad
      end
      local ax,ay,bx,by=list[i+3],list[i+4],list[i+5],list[i+6]
      local x,y=list[i+1]-ax+bx,list[i+2]-ay+by
      if s<0 then x,y,ax,ay=x+2*ax,y+2*ay,-ax,-ay end
      if t<0 then x,y,bx,by=x-2*bx,y-2*by,-bx,-by end
      transform:setMatrix(2*ax/w,-2*bx/h,0,x, 2*ay/w,-2*by/h,0,y, 0,0,1,0, 0,0,0,1)
      g.setColor(list[i+10]/31,list[i+11]/31,list[i+12]/31,list[i+9]/31)
      g.draw(tex.image,quad,transform)
    end
  end
  g.setColor(1,1,1)
end

-- Two black bars close in on the pictures and open again.
local function drawUpper(self,g)
  local hud,frame=self.game.hud,self.p.settings and self.p.settings[6] or 0
  local pale=shade(self,"white")/16
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  g.setScissor(0,self.top*2,512,(160-2*self.top)*2)
  g.draw(self.art.ground)
  g.setScissor()
  cover(g,1,pale)
  g.setScissor(0,self.top*2,512,(160-2*self.top)*2)
  picture(self,g,"old",self.species,self.old)
  picture(self,g,"new",self.target,self.new)
  g.setShader(self.art.shader)
  drawLights(self,g)
  g.setShader()
  g.setScissor()
  local n=min(#self.text,floor(self.shown))
  while n>0 and n<#self.text and self.text:byte(n+1)>=128 and self.text:byte(n+1)<192 do n=n-1 end
  hud:message(self.text:sub(1,n),frame)
  if self.arrow then hud:arrow((self.tick-self.arrow)/rate,frame) end
end

local function drawLower(self,g)
  local art=self.art
  g.setColor(1,1,1)
  g.draw(art.lower)
  if self.menu then
    g.draw(art.panel)
    for i=1,2 do art.font:draw(self.menu[i],24,16+48*i,art.ink) end
    local cell=1
    if self.pressed then cell=floor((self.tick-self.pressed)/4)%2==1 and 1 end
    if cell then art.cursor[cell](128,24+48*self.choice) end
  end
  cover(g,1,shade(self,"white")/16)
end

function Scene:draw()
  local g,game=love.graphics,self.game
  if not self.art then load(self) end
  local black=shade(self,"black")/16
  g.push("all")
  g.scale(2)
  if game.dualScreen then
    game:screen(2)
    if self.panel then self.panel:draw() else drawLower(self,g) end
    cover(g,0,black)
    game:screen(1)
    drawUpper(self,g)
  elseif self.panel then self.panel:draw()
  elseif self.menu then drawLower(self,g)
  else drawUpper(self,g) end
  cover(g,0,black)
  g.pop()
end

return Scene
