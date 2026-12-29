-- The Frontier's own screen (frontier_runtime.c): a room, its scripts and
-- whatever they open. It takes the place of the field as game.pc until a
-- script leaves. See the notes of piece "frontier" for what a place's module
-- may use.
local Input = require("src.core.Input")
local Menus = require("src.core.game4.frontier.Menus")
local Room = require("src.core.game4.frontier.Room")
local Script = require("src.core.game4.frontier.Script")
local App = {rate=30}
App.__index = App
local floor = math.floor
local buttons={z="a",x="b",up="up",down="down",left="left",right="right",escape="start",select="select",l="l",r="r"}

-- room is a number of frontier.maps. data is the challenge that the field
-- prepared, or nil. after is called when it is over.
function App.open(game,room,data,after)
  local self=setmetatable({game=game,cart=game.cart,p=game.player,data=data,after=after,
    light={main=0,sub=0},time=0,left=0,pressed={},keys={},state="start",
    -- What menus and text need to draw, measure and be heard.
    screen={audio=game.audio,font=game.hud and game.hud.font,regular=game.hud and game.hud.regular}},App)
  self.commands=require("src.core.game4.frontier.Commands")
  self.room=Room.new(self.cart,room)
  self.system=Script.new(self,self.room.params.script,self.room.params.bank)
  self.system:start(0)
  game.pc=self
  self:music(self.room.params.music)
  return self
end

function App:hero() return self.p.sprite==97 and 97 or 0 end
function App:roll() return math.random(0,32767) end
function App:music(id)
  local audio=self.game.audio
  if audio and audio.play then audio:play(id,true) end
end

-- ------- what the commands ask for

-- how is as in Menus.message. The window stays until text is nil.
function App:say(text,how)
  how=how or {}
  local settings=self.p.settings or {}
  self.text=Menus.message(self.screen,text,{speed=how.speed or settings[1],quick=how.quick,frame=settings[6] or 0})
end
function App:said() return not self.text or self.text.done or false end

-- Both screens, unless only is "main". color is "black", "white" or "last".
function App:fade(frames,out,color,only)
  if color=="last" then color=self.color or "black" end
  self.fading={frames=frames,time=0,out=out,color=color,only=only}
  self.color=color
end
function App:faded() return not self.fading end
local function fade(self)
  local f=self.fading
  if not f then return end
  local part=math.min(1,f.time/f.frames)
  local level=floor((f.out and part or 1-part)*16)*(f.color=="white" and 1 or -1)
  self.light.main=level
  if f.only~="main" then self.light.sub=level end
  if f.time>f.frames then self.fading=nil end
  f.time=f.time+1
end

function App:change(room,entry) self.next={room=room,entry=entry} end
function App:leave() self.leaving=true end

-- Another screen in the place of the room: frame(keys) is called for every
-- frame until it answers true, draw(g) paints the upper screen and lower(g)
-- the lower one. main="lower" is the one to show where there is only one.
-- Then done is called and the room comes back.
function App:launch(child,done) self.child,self.childDone=child,done end

-- What a script saves is made for the hall in front of the desk, where
-- action 5 of the Tower's command left word that the player goes on
-- (SetFlag966 and FieldTask_ContinueGame_Normal). There everything is as on
-- any other visit.
function App:save()
  local game,p=self.game,self.p
  local back=p.flags["2406"] and p.dynamicWarp
  local at={}
  if back then
    for _,key in ipairs({"map","x","y","z","dir","liftUp","travel"}) do at[key]=p[key] end
    p.map,p.x,p.z,p.dir,p.y,p.liftUp,p.travel=back.map,back.x,back.z,"up",nil,nil,nil
    p.flags["2406"]=nil
    game.world.snapshot=function() end
  end
  game.saveDesk=true
  local ran,ok=pcall(game.save,game)
  game.saveDesk=nil
  if back then
    for _,key in ipairs({"map","x","y","z","dir","liftUp","travel"}) do p[key]=at[key] end
    p.flags["2406"]=true
    game.world.snapshot=nil
  end
  if not ran then error(ok,0) end
  self.saved=ok
  return ok
end

-- OS_ResetSystem: back to the title, from where Continue takes it up again.
function App:restart()
  local game=self.game
  self.state="over"
  if game.events and game.events.thread then game.events.thread=nil end
  game.pc,game.battle,game.frontier,game.events,game.player=nil,nil,nil,nil,nil
  for _,key in ipairs({"dialog","menu","list","motion","fade","shade","follower","buffer","boxes","toast","runNext"}) do
    game[key]=nil
  end
  game.toastTimer=0
  game.title=require("src.core.game4.Title").new(game,game:openSlot())
  game.title:startOpening(game)
end

-- ------- frames

local function close(self)
  local game=self.game
  self.state="over"
  if game.pc==self then game.pc=nil end
  if self.after then self.after(self) end
end

local function rebuild(self)
  local to=self.next
  local walking=self.room
  self.room=Room.new(self.cart,to.room)
  self.menu=nil
  if to.entry then
    local vars=self.system.vars
    self.system=Script.new(self,self.room.params.script,self.room.params.bank)
    self.system.vars=vars
    self.system:start(to.entry)
    self.text=nil
  else self.system.bank=self.room.params.bank end
  walking.objects={}
  self.next=nil
  self:music(self.room.params.music)
end

local function runs(self,keys)
  local state=self.state
  if state=="start" then self.state="run"
  elseif state=="run" then
    if self.leaving then return close(self) end
    if self.next then self.state="free" return end
    self.system:run(self.commands)
    self.room:looks()
    if self.child then self.state="child free" end
  elseif state=="child free" then self.state="child"
  elseif state=="child" then
    if self.child:frame(keys) then
      local child,done=self.child,self.childDone
      self.child,self.childDone=nil,nil
      if done then done(child) end
      self.room:back()
      self:music(self.room.params.music)
      self.state="run"
    end
    return
  elseif state=="free" then self.state="rebuild"
  elseif state=="rebuild" then rebuild(self) self.state="run" end
end

function App:frame()
  local keys=self.pressed
  self.pressed,self.keys={},keys
  self.time=self.time+1
  local menu=self.menu
  runs(self,keys)
  if self.state=="over" then return end
  if self.state=="run" and not self.child then
    self.room:update()
    if self.text then self.text:update(self.menu and {} or keys) end
    if self.menu and self.menu==menu then self.menu:update(keys) end -- not with the button that opened it
    if self.effect and self.effect.update then self.effect:update() end
  end
  if self.state~="child" or not self.child then fade(self) end
end

function App:update(dt)
  -- A battle counts its own time.
  if self.child and self.child.battle and self.state=="child" then
    self.left=0
    self.time=self.time+1
    return runs(self,self.pressed)
  end
  self.left=self.left+dt*App.rate
  local frames=math.min(8,floor(self.left+1e-6))
  self.left=math.max(0,self.left-frames)
  for _=1,frames do
    if self.state=="over" then return end
    self:frame()
  end
end

local function battle(self) return self.state=="child" and self.child and self.child.battle end

function App:action(key)
  local fight=battle(self)
  if fight then return fight:keypressed(key) end
  if buttons[key] then self.pressed[buttons[key]]=true end
end

-- x and y are DS pixels of the screen that is shown, or of one of two. The
-- menus are on the upper one, so they are tapped there. Below, a tap only goes
-- on: touch is true then.
App.upper=true
function App:pointer(x,y,above)
  local fight=battle(self)
  if fight then return not above and fight:mousepressed(x*2,y*2,1) or nil end
  local main=self.state=="child" and self.child and self.child.main or "upper"
  local here=not self.game.dualScreen or (main=="upper")==(above or false)
  if here then self.pressed.touch={x,y} elseif not above then self.pressed.touch=true end
end

-- Whether a button is held, for text and for a place's own screens.
function App.held(name) return Input.state and Input:isDown(name) or false end

-- ------- drawing

local function shade(g,level)
  if level==0 then return end
  local c=level>0 and 1 or 0
  g.setColor(c,c,c,math.abs(level)/16)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

function App:drawUpper(g)
  local hud=self.game.hud
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  if self.state=="child" and self.child then
    if self.child.draw then self.child:draw(g) end
    return shade(g,self.child.light and self.child.light.main or 0)
  end
  if self.state=="run" or self.state=="start" then
    self.room:draw(g,function(rank,which)
      if which=="text" and rank==0 then
        if self.text then self.text:draw(hud) end
        if self.menu and not self.menu.result then self.menu:draw(hud) end
      end
      if self.effect and self.effect.drawAt then self.effect:drawAt(g,rank,which) end
    end)
    if self.effect and self.effect.draw then self.effect:draw(g) end
  end
  shade(g,self.light.main)
end

function App:drawLower(g)
  if self.state=="child" and self.child then
    if self.child.lower then self.child:lower(g) end
    return shade(g,self.child.light and self.child.light.sub or 0)
  end
  Room.lower(self.cart,g)
  shade(g,self.light.sub)
end

function App:draw()
  local g,game=love.graphics,self.game
  local fight=battle(self)
  if fight then
    g.push("all")
    game:screen(1)
    g.origin()
    fight:draw()
    g.pop()
    return
  end
  if game.dualScreen then
    self:drawLower(g)
    g.push("all")
    game:screen(1)
    g.origin()
    g.scale(2)
    self:drawUpper(g)
    g.pop()
  elseif self.state=="child" and self.child and self.child.main=="lower" then self:drawLower(g)
  else self:drawUpper(g) end
end

return App
