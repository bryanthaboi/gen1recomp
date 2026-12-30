-- src/gts/gts.c:140
local Cargo = require("src.online.global.Cargo")
local Flow = require("src.core.game4.Flow")
local Gts = require("src.online.global.Gts")
local Kit = require("src.core.game4.dex.Kit")
local Link = require("src.core.game4.global.Link")
local Sound = require("src.core.game4.field.Sound")
local Storage = require("src.core.game4.boxes.Storage")
local Widgets = require("src.core.game4.battle.Widgets")
local App = {}
Flow.into(App)
for _,part in ipairs({"Draw","Room","Choose","Pick","Desk"}) do
  for name,method in pairs(require("src.core.game4.gts."..part)) do
    assert(not rawget(App,name) or Flow[name],"Two parts of the GTS have the same method")
    App[name]=method
  end
end
App.__index = App

local music = 1156
local texts,names,items = 775,237,222
App.answers={200,248,80,144}
App.sounds={select=1500,page=1504,refuse=1523,login=1548,logoff=1549,arrive=1614,leave=1583}

-- kind is a screen with the steps of this one.
function App.open(game,done,kind)
  local self=setmetatable({game=game,cart=game.cart,player=game.player,audio=game.audio,done=done,
    time=0,tick=0,dark=16,high=16,view=2},kind or App)
  self.kit=Kit.new(game.cart,Widgets.new(game.cart),"a/1/0/0",App.sets)
  self.cargo=Cargo.new(4,game)
  self.gts=Gts.new(Link.terminal(game),self.cargo)
  self.store=Storage.new(game.cart,game.player)
  self.room={y=-20,anim=0,people={}}
  game.pc=self
  if self.prepare then self:prepare() end
  if game.audio then game.audio:play(self.music or music,true) end
  self:run(function() self:main() end)
  return self
end

function App:close()
  local game=self.game
  self.closed,game.pc=true,nil
  if game.audio then game.audio:play(game.player.map) end
  Sound.ambient(game)
  self.done(1)
end

function App:text(id,values) return (self.game.dialogue:message(texts,id,values,true) or ""):gsub("[\r\n\f ]+$","") end
function App:species(id) return self.game.dialogue:message(names,id) end
function App:item(id) return id and id>0 and self.game.dialogue:message(items,id) or "" end
function App:called(mon) return mon.nickname or self:species(mon.species) end
function App:effect(name) Sound.effect(self.game,self.sounds[name]) end

-- ------- messages and answers

function App:write(text)
  self.words,self.shown={text=text},0
  repeat
    self:wait()
    self.shown=self.shown+1
    if self.key=="z" or self.key=="x" or self.tap then self.shown=#text end
    self.key,self.tap=nil,nil
  until self.shown>=#text
end
function App:say(id,values) self:write(self:text(id,values)) end
function App:hush() self.words=nil end

function App:pause()
  self.words.waits=true
  repeat
    local key,x=self:poll()
  until key=="z" or key=="x" or x
  self:effect("select")
  self:hush()
end
function App:tell(id,values)
  self:say(id,values)
  self:pause()
end

-- src/gts/gts.c:509
function App:ask(id,values,no)
  if id then self:say(id,values) end
  local q={no=no or false}
  self.question=q
  local answer
  repeat
    local key,x,y=self:poll()
    if key=="up" or key=="down" then
      q.no=not q.no
      self:effect("select")
    elseif key=="z" then answer=not q.no
    elseif key=="x" then answer=false
    elseif x then
      local box=self.answers
      if x>=box[1] and x<box[2] and y>=box[3] and y<box[4] then answer=2*y<box[3]+box[4] end
    end
  until answer~=nil
  self:effect("select")
  q.no=not answer
  self:wait(9,function(i) q.dim=math.floor(i/2)%2==1 end)
  self.question=nil
  self:hush()
  return answer
end

-- src/gts/gts_select_mon.c:930
function App:choice(ids)
  local menu={at=1,top=136-16*#ids}
  for i,id in ipairs(ids) do menu[i]=self:text(id) end
  self.menu=menu
  local picked
  repeat
    local key,x,y=self:poll()
    if key=="up" or key=="down" then
      menu.at=(menu.at-1+(key=="up" and -1 or 1))%#ids+1
      self:effect("select")
    elseif key=="z" then picked=menu.at
    elseif key=="x" then picked=#ids
    elseif x and x>=152 and y>=menu.top and y<menu.top+16*#ids then picked=math.floor((y-menu.top)/16)+1 end
  until picked
  self:effect("select")
  self.menu=nil
  self:hush()
  return picked
end

-- ------- other screens

function App:visit(open)
  self:both(16)
  self.detail=open(function() self.detail=nil end)
  self.detail.audio,self.detail.game=self.game.audio,self.game
  repeat self:wait() until not self.detail
  self.key,self.tap=nil,nil
end

function App:both(to)
  self:fade(to,3)
  self.high=to
end

function App:turn(scene)
  self:fade(16,3)
  self.scene=scene
  self.selector,self.menu,self.question=nil,nil,nil
  self:hush()
  if self.high>0 then self.high=0 end
  self:fade(0,3)
end

function App:action(key)
  local sub=self.detail
  if key=="escape" and not (sub and sub.pointer) then key="x" end
  if not sub then return self:keypressed(key) end
  if sub.keypressed then return sub:keypressed(key) end
  return sub:action(key=="escape" and "start" or key)
end
function App:pointer(x,y)
  local sub=self.detail
  if not sub then return self:mousepressed(2*x,2*y,1) end
  if sub.mousepressed then return sub:mousepressed(2*x,2*y,1) end
  return sub:pointer(x,y)
end

function App:update(dt)
  if self.detail and self.detail.update then self.detail:update(dt) end
  return Flow.update(self,dt)
end

return App
