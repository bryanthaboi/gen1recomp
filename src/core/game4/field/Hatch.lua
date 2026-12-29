-- The hatching screen (hatch_egg_app.c, hatch_egg_gfx.c). The scene runs as a
-- coroutine that yields once per 30 Hz update, in the order of the original
-- state machine. The save changes only after the Egg has opened.
local DSHooks=require("src.mods.DSHooks")
local Runtime=require("src.mods.Runtime")
local Input = require("src.core.Input")
local Art = require("src.core.game4.UiArt")
local Particles = require("src.core.game4.battle.Particles")
local Portrait = require("src.core.game4.battle.Portrait")
local Shiny = require("src.core.game4.battle.Shiny")
local Widgets = require("src.core.game4.battle.Widgets")
local Sound = require("src.core.game4.field.Sound")
local Hatch = {}
Hatch.__index = Hatch

local path, shells, buttons = "a/1/1/5", "a/1/1/6", "a/2/3/7"
local rate, white = 30, 0x7fff
local music, jingle, crack, burst = 1011, 1188, 1812, 1799
local yield, floor = coroutine.yield, math.floor

-- sHatchEggShakeOffsets and sHatchEggShakeScales. Offsets add up, so each
-- shake ends where it began. A scale of 0 keeps the previous one.
local shakes = {
  {x={-1,1,1,-1,-1,1,1,-1,0,0}, y={}, sx={1}, sy={1}},
  {x={-2,2,2,-2,-2,2,2,-2,0}, y={0,0,1,1,0,-1,-1,0,0},
    sx={1,1,1.1,1.1,1.1,1.1,1.1,1,1}, sy={1,1,.9,.9,.9,.9,.9,1,1}},
  {x={-3,3,3,-3,-3,3,0,0,0,0}, y={0,0,1,1,1,-1,-1,-1,0,0},
    sx={1,1.1,1.1,1.2,1.2,1.2,1.1,1.1,1}, sy={1,1,.9,.8,.7,.7,.8,.9,1,1}},
}

local function wait(ticks) for _=1,ticks do yield() end end

local function shake(self,kind,hit)
  local s=shakes[kind]
  for i=1,#s.x do
    self.x,self.y=self.x+s.x[i],self.y+(s.y[i] or 0)
    if s.sx[i] then self.sx,self.sy=s.sx[i],s.sy[i] end
    if hit and i==6 then hit() end
    yield()
  end
end

local function emit(self,id)
  local e=self.shells.emitters[id]
  local at=self.tick+e.offset
  self.clouds[#self.clouds+1]={set=self.shells,e=e,at=at,untilFrame=at+e.span+e.life,
    origin={x=128,y=96}}
end

local function settle(self)
  while true do
    local running
    for _,c in ipairs(self.clouds) do running=running or self.tick<c.untilFrame end
    if not running then return end
    yield()
  end
end

local function say(self,id)
  local game=self.game
  self.text=game.dialogue:message(187,id,game.dialogue:message(237,self.record.species))
  self.shown=0
end

local function printing(self) return self.shown<#self.text end

local function playing(audio,name) return audio[name] and audio[name](audio) end

local function fade(self,from,to)
  for i=1,6 do
    self.black=from+(to-from)*i/6
    yield()
  end
end

local function scene(self)
  local game,record=self.game,self.record
  local audio=game.audio
  local function effect(id) Sound.effect(game,id) end
  fade(self,0,1)
  self.field=nil
  if audio.ambient then audio:ambient(nil) end
  if audio.stopMusic then audio:stopMusic() end
  fade(self,1,0)
  audio:play(music,true)
  wait(26)
  effect(crack)
  wait(2)
  self.cell=1
  wait(1)
  shake(self,1)
  effect(crack)
  self.cell=2
  wait(1)
  shake(self,1)
  wait(2)
  shake(self,2,function() effect(crack);self.cell=3;emit(self,0) end)
  wait(2)
  settle(self)
  wait(1)
  shake(self,3,function() effect(crack);self.cell=4;emit(self,1) end)
  wait(2)
  settle(self)
  wait(1)
  shake(self,3,function() effect(burst);self.cell=5;emit(self,2);emit(self,3) end)
  self.cell=nil
  wait(10)
  -- The bars open while the screen turns white behind them.
  for i=0,16 do
    self.flash,self.slide=math.min(16,i*2),math.min(48,i*4)
    yield()
  end
  self.slide,self.message,self.fade=nil,true,16
  wait(26)
  for i=0,16 do
    self.flash,self.fade=math.max(0,16-i*2),16-i
    yield()
  end
  settle(self)
  self.entry=self.tick
  Sound.cry(game,record)
  say(self,0)
  yield()
  while playing(audio,"cryPlaying") do yield() end
  if audio.fanfare then audio:fanfare(jingle) end
  while playing(audio,"fanfarePlaying") or printing(self) do yield() end
  say(self,1)
  while printing(self) or self.tick-self.entry<self.motion do yield() end
  self.choice=1
  while not self.pressed do yield() end
  wait(14)
  local named=self.choice==1
  self.choice=nil
  fade(self,0,1)
  return named
end

local function copy(value)
  if type(value)~="table" then return value end
  local out={}
  for key,item in pairs(value) do out[key]=copy(item) end
  return out
end

local function finish(self,named)
  local game,record=self.game,self.record
  local egg=copy(record)
  local function leave()
    local slot
    for i,member in ipairs(game.player.party) do if member==record then slot=i end end
    if slot and DSHooks.live(game) and Runtime.wants("egg.hatched") then
      Runtime.emit("egg.hatched",{mon=record,egg=egg,slot=slot,species=egg.species,
        nickname=record.nickname~="" and record.nickname or nil})
    end
    game.audio:play(game.player.map)
    Sound.ambient(game)
    game.fade=0.22
    self.done()
  end
  game.pc=nil
  require("src.core.game4.field.Egg").open(game.cart,game.player,record)
  if not named then return leave() end
  game:naming("pokemon",record,function(name)
    record.nickname=name
    leave()
  end)
end

function Hatch.new(game,record,done)
  local cart=game.cart
  local timing=Portrait.timing(cart,record.species,false)
  return setmetatable({game=game,record=record,done=done,tick=0,time=0,x=128,y=120,sx=1,sy=1,
    cell=0,black=0,flash=0,slide=0,field=true,clouds={},text="",shown=0,
    motion=math.ceil(timing.duration*rate),shells=Particles.decode(cart:member(shells,0)),
    thread=coroutine.create(scene)},Hatch)
end

function Hatch:update(dt)
  if not self.thread then return end
  if printing(self) then
    local settings=self.game.player.settings
    local speed=({20,40,60})[(settings and settings[1] or 1)+1]
    self.shown=self.shown+dt*(Input.state and Input:isDown("b") and 180 or speed)
  end
  self.time=self.time+dt
  while self.thread and (self.tick+1)/rate<=self.time+1e-6 do
    self.tick=self.tick+1
    local ok,named=coroutine.resume(self.thread,self)
    if not ok then error(debug.traceback(self.thread,named),0) end
    if coroutine.status(self.thread)=="dead" then
      self.thread=nil
      finish(self,named)
    end
  end
end

local function press(self,choice)
  self.choice,self.pressed=choice,self.tick
  Sound.effect(self.game,Sound.select)
end

function Hatch:action(key)
  if self.choice and not self.pressed then
    if key=="z" then press(self,self.choice)
    elseif key=="x" then press(self,2)
    elseif key=="up" and self.choice==2 or key=="down" and self.choice==1 then
      self.choice=3-self.choice
      Sound.effect(self.game,Sound.select)
    end
  elseif (key=="z" or key=="x") and printing(self) then self.shown=#self.text end
end

-- With one screen the choice uses the field's own Yes/No buttons.
function Hatch:pointer(x,y)
  if not self.choice or self.pressed then return self:action("z") end
  if self.game.dualScreen then
    if x<3 or x>251 then return end
    if y>=50 and y<=92 then press(self,1) elseif y>=99 and y<=140 then press(self,2) end
  elseif x>=208 and y>=80 and y<144 then press(self,y<112 and 1 or 2) end
end

-- These palettes keep only the banks they use, so the size in the header is
-- larger than the data that follows it.
local function colors(cart,id)
  local data=Art.member(cart,path,id)
  local size=data:byte(21)+data:byte(22)*256-24
  return data:sub(1,32)..string.char(size%256,floor(size/256)).."\0\0"..data:sub(37)
end

local function load(self)
  local cart=self.game.cart
  local ink=colors(cart,9)
  local art={ground=Art.screen(cart,path,0,1,colors(cart,8),{opaque=true}),
    bar=Art.cell(cart,path,7,6,0,10,0,2),egg={},
    lower=Art.screen(cart,buttons,1,9,0,{opaque=true}),panel=Art.screen(cart,buttons,1,10,0),
    cursor={[0]=Art.cell(cart,buttons,12,13,0,11),Art.cell(cart,buttons,12,13,1,11)},
    font=require("src.core.game4.Font").new(cart,4)}
  for i=0,5 do art.egg[i]=Art.cell(cart,path,4,3,i,ink,0,2) end
  local text=Widgets.colors(cart,"a/0/1/6",9)
  art.ink={align="center",color=text[1],shadow=text[2]}
  self.art=art
end

local function cover(g,r,alpha,y,h)
  if alpha<=0 then return end
  g.setColor(r,r,r,alpha)
  g.rectangle("fill",0,y or 0,256,h or 192)
  g.setColor(1,1,1)
end

local function drawMon(self,g)
  local r=self.record
  local cart,female=self.game.cart,r.gender==1
  local pose=self.entry and Portrait.pose(cart,r.species,false,(self.tick-self.entry)/rate)
    or {frame=1,x=0,y=0,sx=1,sy=1,rotation=0}
  if self.fade>0 then
    pose={frame=1,x=0,y=0,sx=1,sy=1,rotation=0,fade=self.fade,color=white}
  end
  local y=96+Portrait.lift(cart,Portrait.of(r),false,female)
  g.draw(Portrait.get(cart,Portrait.of(r),false,pose,female,Shiny.of(self.game.player,r)),floor(128+pose.x+.5),floor(y+pose.y+.5),
    pose.rotation,pose.sx,pose.sy,40,40)
end

local function drawUpper(self,g)
  local art=self.art
  g.setColor(1,1,1)
  g.draw(art.ground)
  if self.cell then
    g.push()
    g.translate(self.x,self.y)
    g.scale(self.sx,self.sy)
    art.egg[self.cell](0,0)
    g.pop()
  end
  cover(g,1,self.flash/16)
  if self.message then drawMon(self,g) end
  Particles.draw(g,{clouds=self.clouds,frame=self.tick})
  if self.slide then
    art.bar(0,-16-self.slide)
    art.bar(0,144+self.slide)
  end
  if self.message then
    local hud,settings=self.game.hud,self.game.player.settings
    local n=math.min(#self.text,floor(self.shown))
    while n>0 and n<#self.text and self.text:byte(n+1)>=128 and self.text:byte(n+1)<192 do n=n-1 end
    hud:message(self.text:sub(1,n),settings and settings[6] or 0)
    if self.choice and not self.pressed and not self.game.dualScreen then hud:yesNo(self.choice==2) end
    cover(g,1,self.flash/16,144,48)
  end
end

-- Pressing a button blinks its outline before the menu closes.
local function drawLower(self,g)
  local art=self.art
  g.setColor(1,1,1)
  g.draw(art.lower)
  if not self.choice then return end
  g.draw(art.panel)
  for i=1,2 do art.font:draw(self.game.dialogue:message(187,1+i),128,16+48*i,art.ink) end
  local cell=1
  if self.pressed then cell=floor((self.tick-self.pressed)/4)%2==1 and 1 end
  if cell then art.cursor[cell](128,24+48*self.choice) end
end

function Hatch:draw()
  local g,game=love.graphics,self.game
  if self.field then
    g.push("all")
    g.origin()
    if game.dualScreen then game:screen(1) end
    game:field()
    g.pop()
  elseif not self.art then load(self) end
  if game.dualScreen then
    game:screen(2)
    if not self.field then drawLower(self,g) end
    cover(g,0,self.black)
    game:screen(1)
  end
  if not self.field then drawUpper(self,g) end
  cover(g,0,self.black)
end

return Hatch
