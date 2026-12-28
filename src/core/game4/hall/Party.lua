-- The whole party of the new Champion on one picture, with lights, confetti
-- and two camera flashes (register_hall_of_fame.c). Like Register.lua it moves
-- 60 times a second, and flashes and fades start on the main loop's 30.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Fade = require("src.core.game4.hall.Fade")
local Font = require("src.core.game4.Font")
local Portrait = require("src.core.game4.battle.Portrait")
local Shiny = require("src.core.game4.battle.Shiny")
local Sound = require("src.core.game4.field.Sound")
local Sprites = require("src.core.game4.hall.Sprites")
local Trainer = require("src.core.game4.battle.Trainer")
local Walker = require("src.core.game4.hall.Walker")
local Widgets = require("src.core.game4.battle.Widgets")
local Actors = require("src.core.game4.Actors")
local Party = {}
Party.__index = Party

local path, bank = "a/1/0/1", 180
local flash, cheers = 2329, 2330
local yield, floor = coroutine.yield, math.floor
local white = {frame=1,fade=16,color=0x7fff}
local PLAYER = 12 -- its shadow's row; the player follows seven later

-- A size, kept as a 32-bit float.
local function float(v)
  local exponent = floor(v/0x800000)%256
  return exponent == 0 and 0 or (1+v%0x800000/0x800000)*2^(exponent-127)
end

-- Where everything flies to: overlay 63 lists starts, ends and sizes.
local function tables(cart)
  local r = Binary.reader(cart:tableAt(63,0x3F98,27*16))
  local list = {}
  for i=0,26 do
    local at = i*16
    list[i] = {r.s16(at),r.s16(at+2),r.s16(at+4),r.s16(at+6),float(r.u32(at+8)),float(r.u32(at+12))}
  end
  return list
end

-- RegisterHallOfFame_MonSpritePosScaleAnimStep, with its rounding.
local function between(row,duration,step)
  local function part(from,to)
    local way = floor(floor(math.abs(to-from)*256/duration)*step/256)
    return to < from and from-way or from+way
  end
  return part(row[1],row[3]),part(row[2],row[4]),row[5]+(row[6]-row[5])*step/duration
end

-- ------- six lights that swing to and fro, 60 times a second

local lamps = {
  {-2925,20,1.5,31,31,12},{-1757,60,1.375,31,31,16},{-586,40,1.25,31,28,8},
  {586,140,1.5,31,31,12},{1757,120,1.375,31,31,16},{2925,160,1.25,31,28,8},
}

local function lights()
  local list = {}
  for i,l in ipairs(lamps) do list[i] = {x=l[1]/4096,angle=l[2],speed=l[3],color={l[4]/31,l[5]/31,l[6]/31,17/32}} end
  return list
end

local function swing(list)
  for _,l in ipairs(list) do
    l.angle = l.angle+l.speed
    if l.speed > 0 and l.angle >= 170 or l.speed < 0 and l.angle <= 10 then l.speed = -l.speed end
  end
end

-- ------- 48 pieces of confetti, 30 times a second

local papers = {{16,28,21},{31,16,29},{8,8,31},{6,31,31},{31,31,0},{9,31,0},{31,18,0},{22,0,31}}

-- They fall the same way every time, from a fixed seed.
local function confetti()
  local seed,list = 13716,{}
  local function random(n)
    local low = seed%65536
    seed = (((seed-low)/65536*0x4E6D+low*0x41C6)%65536*65536+low*0x4E6D+0x6073)%4294967296
    return floor(seed/65536)%n
  end
  for i=1,48 do
    local p = {color=papers[(i-1)%8+1]}
    p.x,p.y,p.z = random(8192)-4096,random(8192)+4096,random(656)-328
    p.top = p.y+205 -- the edge that decides when it starts over
    for _=1,4 do p.speed = {random(512)+512,random(512)+512,random(512)+512} end
    local turns = random(8)
    p.turn = {p.speed[1]*turns,p.speed[2]*turns,p.speed[3]*turns}
    list[i] = p
  end
  return list
end

local function fall(list)
  for _,p in ipairs(list) do
    p.top = p.top-85
    if p.top <= -4096 then p.top = p.top+8192 end
    for i=1,3 do p.turn[i] = (p.turn[i]+p.speed[i])%65536 end
  end
end

-- One piece turned about its own middle: Z, then Y, then X.
local function turned(p,x,y,z)
  local a = 2*math.pi/65536
  local c,s = math.cos(p.turn[3]*a),math.sin(p.turn[3]*a)
  x,y = x*c-y*s,x*s+y*c
  c,s = math.cos(p.turn[2]*a),math.sin(p.turn[2]*a)
  x,z = x*c+z*s,z*c-x*s
  c,s = math.cos(p.turn[1]*a),math.sin(p.turn[1]*a)
  return x,y*c-z*s,y*s+z*c
end

-- The DS lights each piece twice, in grey from below and in its own colour
-- from above, on top of the colour it has by itself.
local function shine(p)
  local _,y,z = turned(p,0,0,-1)
  local h = math.sqrt(.5)
  local out = {p.color[1],p.color[2],p.color[3]}
  for i,l in ipairs({{h,-h},{-h,h}}) do
    local diffuse = math.max(0,-(l[1]*y+l[2]*z))
    local gloss = math.max(0,-(l[1]*y+(l[2]-1)*z)/2)
    gloss = math.max(0,2*gloss*gloss-1)
    for j=1,3 do out[j] = out[j]+(i == 1 and 11 or p.color[j])*(diffuse*20/31+gloss) end
  end
  return math.min(1,out[1]/31),math.min(1,out[2]/31),math.min(1,out[3]/31)
end

-- ------- the scene

local function wait(n) for _=1,n+1 do yield() end end

local function scene(self)
  local rows,at = self.rows,self.at
  repeat yield() until self.fade.done and self.time%2 == 0
  wait(20)
  for i=0,5 do
    for step=0,6 do
      at[i] = {between(rows[i],6,step)}
      yield()
    end
  end
  wait(32)
  self.wish,self.begin = 40,true
  yield()
  for step=0,80 do
    self.blend = step < 80 and floor(floor(0x100000/80)*step/0x10000) or nil
    for i=6,PLAYER do at[i] = {between(rows[i],80,step)} end
    yield()
  end
  repeat yield() until self.fade.done and self.pressed
  self.wish = 15
  yield()
  -- The picture is taken again while they step together. It stops half way if
  -- the first flash of this lasts longer.
  local step,leaving = 0,false
  repeat
    if not leaving then
      self.blend = floor(floor(0x100000/60)*step/0x10000)
      if step < 30 then step = step+1
      elseif self.fade.done then self.wishOut,leaving = 15,true end
    end
    for i=0,5 do
      at[i] = {between(rows[13+i],60,step)}
      at[6+i] = {between(rows[20+i],60,step)}
    end
    at.player,at[PLAYER] = {between(rows[19],60,step)},{between(rows[26],60,step)}
    local over = step == 60 and self.fade.done and not self.wishOut
    if leaving and step < 60 then step = step+1 end
    yield()
  until over
  for _=1,8 do yield() end
end

function Party.new(game,party)
  local cart,p = game.cart,game.player
  local self = setmetatable({game=game,time=0,fade=Fade.new(6),mons={},at={},scroll=0,rows=tables(cart),
    random=math.random,thread=coroutine.create(scene)},Party)
  for i,record in ipairs(party) do
    self.mons[i-1] = {species=record.species,form=record.form,pid=record.pid,female=Walker.gender(cart,record) == 1,shiny=Shiny.of(p,record)}
  end
  for i=0,PLAYER do local row = self.rows[i]; self.at[i] = {row[1],row[2],row[5]} end
  self.at.player = {128,128,1}
  self.trainer = {class=p.sprite == Actors.female and 1 or 0}
  self.twinkle = {delay=0,wait=0}
  return self
end

local function main(self)
  self.fade:tick()
  if self.begin then
    self.begin,self.shown = nil,true
    self.lights,self.paper = lights(),confetti()
  end
  if self.paper then fall(self.paper) end
  if self.wish then
    self.fade,self.wish = Fade.new(self.wish,false,true),nil
    Sound.effect(self.game,flash)
    Sound.effect(self.game,cheers)
  end
  if self.wishOut then self.fade,self.wishOut = Fade.new(self.wishOut,true),nil end
end

function Party:tick()
  if self.done then return end
  self.time = self.time+1
  if self.time%2 == 0 then main(self) end
  if self.lights then
    swing(self.lights)
    self.scroll = self.scroll-2
    local t = self.twinkle
    if t.wait == t.delay then
      t.x,t.y,t.from = self.random(224)+15,self.random(64)+15,self.time
      t.delay,t.wait = self.random(255)+27,0
    else t.wait = t.wait+1 end
  end
  local ok,why = coroutine.resume(self.thread,self)
  if not ok then error(debug.traceback(self.thread,why),0) end
  self.pressed = nil
  self.done = coroutine.status(self.thread) == "dead"
end

function Party:action(key) if key == "z" or key == "x" then self.pressed = true end end
function Party:pointer() self.pressed = true end

-- ------- drawing

local function load(self)
  local cart = self.game.cart
  local ink = Widgets.colors(cart,"a/0/1/6",7)
  self.art = {font=Font.new(cart),ink={align="center",color=ink[15],shadow=ink[2]},ground=ink[1],
    stripes=Art.screen(cart,path,7,5,8),wall=Art.screen(cart,path,7,6,8),
    twinkle=Sprites.new(cart,path,16,17,18,19),quad=love.graphics.newQuad(0,0,256,192,256,256)}
  self.art.stripes:setWrap("repeat","repeat")
end

local function mon(self,g,i,look,at)
  local m = self.mons[i]
  g.draw(Portrait.get(self.game.cart,Portrait.of(m),false,look,m.female,m.shiny),at[1],at[2],0,at[3],at[3],40,40)
end

local function player(self,g,at)
  g.push()
  g.translate(at[1],at[2])
  g.scale(at[3])
  Trainer.draw(self.game.cart,self.trainer,-40,-40,1)
  g.pop()
end

local function papersAt(self,g,behind)
  for _,p in ipairs(self.paper) do
    if (p.z > 0) == behind then
      local points = {}
      for _,v in ipairs({{-155,-204},{155,-204},{155,204},{-155,204}}) do
        local x,y = turned(p,v[1],v[2],0)
        points[#points+1] = 128*(1+(p.x-155+x)/4096)
        points[#points+1] = 96*(1-(p.top-409+y)/4096)
      end
      -- The DS shows them in every other picture only, which looks like this.
      local r,b,c = shine(p)
      g.setColor(r,b,c,.5)
      g.polygon("fill",points)
    end
  end
end

local function lamplight(self,g)
  for _,l in ipairs(self.lights) do
    local a = math.rad(floor(l.angle))
    local x,y = l.x+2.5*math.cos(a),-1+2.5*math.sin(a)
    local function at(u,v) return 128*(1+u),96*(1-v) end
    local x1,y1 = at(l.x-80/4096,-1)
    local x2,y2 = at(l.x+80/4096,-1)
    local x3,y3 = at(x+.140625,y)
    local x4,y4 = at(x-.140625,y)
    g.setColor(l.color)
    g.polygon("fill",x1,y1,x2,y2,x3,y3,x4,y4)
  end
end

function Party:draw()
  local g,at = love.graphics,self.at
  if not self.art then load(self) end
  local art = self.art
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  if self.shown then
    local level = self.blend and self.blend/16 or 1
    g.draw(art.wall)
    g.setColor(0,0,0,level)
    for i=5,0,-1 do if self.mons[i] then mon(self,g,i,1,at[6+i]) end end
    player(self,g,at[PLAYER])
    g.setColor(1,1,1,level)
    art.quad:setViewport(self.scroll%256,0,256,192)
    g.draw(art.stripes,art.quad)
    g.setColor(1,1,1)
  end
  for i=5,0,-1 do if self.mons[i] then mon(self,g,i,self.shown and 1 or white,at[i]) end end
  if self.shown then
    player(self,g,at.player)
    local t = self.twinkle
    if t.x then
      local tick = floor((self.time-t.from)/2)
      if not art.twinkle:over(0,tick) then art.twinkle:draw(0,tick,t.x,t.y) end
    end
    papersAt(self,g,true)
    lamplight(self,g)
    papersAt(self,g,false)
    g.setColor(1,1,1)
    self:words(g)
  end
  self.fade:draw(g)
end

function Party:words(g)
  local art,p,text = self.art,self.game.player,self.game.dialogue
  g.setColor(art.ground)
  g.rectangle("fill",0,0,256,16)
  g.rectangle("fill",0,176,256,16)
  g.setColor(1,1,1)
  art.font:draw(text:message(bank,16),128,0,art.ink)
  local minutes = math.min(59999,floor((p.playtime or 0)/60))
  art.font:draw(text:message(bank,17,{p.name,("%05d"):format(p.trainerId%65536),
    tostring(floor(minutes/60)),("%02d"):format(minutes%60)}),128,176,art.ink)
end

return Party
