-- A Frontier Brain steps in (frontier_brain_intro.c): a band opens across the
-- room, sparks burst, and the Brain slides in from the right with a name.
-- Brains: 1 Palmer, 2 and 3 Thorton, 4 Darach and Caitlin, 5 Argenta,
-- 6 Dahlia, in the order of the original's table.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Graphics = require("src.import.gen5.Graphics")
local Room = require("src.core.game4.frontier.Room")
local Intro = {music=1147}
Intro.__index = Intro
local path = "a/1/0/9"
local max, min = math.max, math.min

local function files(cart,brain)
  local r,at=Binary.reader(cart:table("frontier.brains")),(brain-1)*12
  local list={name=r.u16(at)}
  for i,name in ipairs({"palette","char","cell","anim","bgPalette","bgChar","bgScreen"}) do list[name]=r.u8(at+3+i) end
  return list
end

function Intro.new(app,brain)
    return setmetatable({app=app,brain=brain,files=files(app.cart,brain),state=1,x=app.room.x,y=app.room.y,
    top=80,bottom=80,cycle=0,burst={count=0,timer=0,age={0,0,0,0}}},Intro)
end

-- ------- its steps, a frame each unless they wait

local function fade(app,frames,out,only) app:fade(frames,out,"white",only) end
local function faded(self) return self.app:faded() end
local function wait(frames)
  return function(self)
    self.timer=(self.timer or frames)-1
    if self.timer>=0 then return end
    self.timer=nil
    return true
  end
end
local steps={
  function() return true end,
  function(self) fade(self.app,3,true) return true end, faded,
  function(self) fade(self.app,3,false,"main") return true end, faded,
  function(self)
    self.top,self.bottom=max(46,self.top-8),min(114,self.bottom+8)
    self.open=true
    return self.top==46
  end,
  function() return true end,
  wait(10),
  function(self)
    local b=self.burst
    local done=b.count>=4
    if not done then
      b.timer=b.timer-1
      if b.timer<=0 then b.timer,b.count=3,b.count+1 end
    end
    for i=1,b.count do
      if b.age[i]>=6 then else done=false end
      b.age[i]=min(6,b.age[i]+1)
    end
    return done
  end,
  function() return true end,
  function(self)
    if not self.slide then self.slide=256+self.x return end
    self.slide=max(208,self.slide-15)
    return self.slide==208
  end,
  function() return true end, wait(10),
  function(self) fade(self.app,3,true,"main") return true end, faded,
  function(self)
    self.named=true
    self.app.room.dim,self.app.room.darkMen=14,14
    return true
  end,
  function(self) fade(self.app,3,false,"main") return true end, faded, wait(26),
  function(self) fade(self.app,15,true,"main") return true end, faded,
  function(self)
    self.app.room.dim,self.app.room.darkMen=nil,nil
    self.app.light.main,self.app.light.sub=16,16
    self.over=true
  end,
}

function Intro:update()
  self.cycle=(self.cycle+1)%8
  if not self.over and steps[self.state](self) then self.state=self.state+1 end
end

-- ------- drawing

local function load(self)
  if self.art then return self.art end
  local cart,f=self.app.cart,self.files
  local art={bands={}}
  -- The band's sixteen colors turn eight times.
  for i=0,7 do
    art.bands[i]=Art.screen(cart,path,f.bgChar,f.bgScreen,f.bgPalette,{bank=-i})
  end
  local function first(cells,anims,seq)
    local run=Animation.nanr(Art.member(cart,path,anims)).animations[seq+1]
    return run.frames[1].cell_id
  end
  art.brain=Art.cell(cart,path,f.char,f.cell,first(f.cell,f.anim,0),f.palette,0,4)
  local ink=Graphics.nclr(Art.member(cart,path,16)).colors
  local function color(c) return {c.r/255,c.g/255,c.b/255} end
  art.ink={color=color(ink[2]),shadow=color(ink[3])}
  art.spark=Art.cell(cart,path,204,205,first(205,206,0),59,0,4)
  self.art=art
  return art
end

function Intro:drawAt(g,rank,which)
  if rank~=0 then return end
  if which=="text" then
    if self.open and self.bottom>self.top then
      local art=load(self)
      Room.clip(g,0,self.top,256,self.bottom-self.top,g.draw,art.bands[self.cycle],0,0)
    end
    return
  end
  local art=load(self)
  local x,y=self.x-self.app.room.x,self.y-self.app.room.y
  local dark=self.named and 1 or 2/16
  if self.slide then
    g.setColor(dark,dark,dark)
    art.brain(self.slide-self.app.room.x,y+80)
    g.setColor(1,1,1)
  end
  if self.named then
    local hud=self.app.game.hud
    local text=hud and self.app.system.dialogue:message(729,self.files.name)
    if text then hud.regular:draw(text,x+116,y+80,art.ink) end
  end
  for i=1,self.burst.count do
    local shade=self.named and 2/16 or 1
    g.setColor(shade,shade,shade)
    local size=i==4 and 1 or 2-min(6,self.burst.age[i])/6
    g.push()
    g.translate(x+72,y+82)
    g.scale(size)
    art.spark(0,0)
    g.pop()
  end
  g.setColor(1,1,1)
end

return Intro
