-- Plays the field headlessly with the real maps, scripts and messages. Walks
-- use legal inputs only. Battles return the result the test asks for.
local Choices=require("src.core.game4.field.Choices")
local Game=require("src.core.Game4")
local World=require("src.core.game4.World")
local Profile=require("src.core.game4.Profile")
local SaveData=require("src.core.SaveData")
local route=require("tests.gen4.world_test")
local Run={}
Run.__index=Run
local function noop() end

-- opts.random replaces the encounter roll. The default never starts one.
function Run.new(cart,player,opts)
  opts=opts or {}
  local self=setmetatable({cart=cart,messages={},battles={},names={},sounds={},refuse={},
    lose={},blackouts=0,-- the highest roll of a range, as math.random(a,b) would
    random=opts.random or function(a,b) return b or a or 100 end,onMessage=opts.onMessage},Run)
  local game=Game.new(cart.version)
  game.input:init(true)
  game.cart,game.strict=cart,true
  game.dialogue=require("src.core.game4.Dialogue").new(cart)
  game.font=require("src.core.game4.Font").new(cart)
  game.hud=require("src.core.game4.Hud").new(cart,game.font)
  game.scene={lifting=noop,update=noop}
  game.audio={play=function(_,id) self.sounds[id]=true end,cry=noop,stopEffect=noop,
    effect=function(_,id) self.sounds[id]=true end}
  function game.onMessage(_,bank,id,text)
    self.messages[bank.."/"..id]=assert(text)
    if self.onMessage then self.onMessage(self,bank,id,text) end
  end
  function game.challenge(_,kind,id,after,second)
    local name=id or kind
    self.battles[name]=(self.battles[name] or 0)+1
    self.last={kind=kind,id=id,second=second}
    after(self.lose[name] and "lost" or "won")
  end
  local whiteOut=game.whiteOut
  function game.whiteOut(...)
    self.blackouts=self.blackouts+1
    return whiteOut(...)
  end
  function game.naming(_,kind,_,after) after(self.names[kind] or "Silver") end
  self.game=game
  self:load(player)
  return self
end

function Run:load(player)
  local game=self.game
  self.p,self.w=player,World.new(self.cart,self.random)
  self.w:setPlayer(player)
  game.world,game.player,game.events=self.w,player,nil
  game:place()
  self.ev=game.events
  self:drain()
end

-- Starts a fresh visit somewhere else, without the way there.
function Run:go(map,x,z,face)
  local p=self.p
  p.map,p.x,p.z,p.y,p.dir=map,x,z,nil,face or p.dir
  self:load(p)
  if face then self:talk(face) end
  return self
end

-- Save and Continue, through the real encoder and the title's check.
function Run:save()
  local game,p=self.game,self.p
  assert(not self.ev.thread and not game.motion,"Cannot save now")
  p.actors=self.w:snapshot(p.map)
  local text=SaveData.encode(p)
  p.actors=nil
  return text
end
-- Returns whether Continue brought back exactly what was saved.
function Run:continue(text)
  text=text or self:save()
  local p=assert(SaveData.decode(text))
  local w=World.new(self.cart,self.random)
  w:setPlayer(p)
  w:restore(p.map,p.actors)
  assert(Profile.valid(w,p),"The saved game on map "..p.map.." is refused")
  self:load(p)
  local again=self:save()
  if again==text then return true end
  local a,b=text:gmatch("[^\n]+"),again:gmatch("[^\n]+")
  repeat
    local x,y=a(),b()
    if x~=y then print("map "..p.map.." saved "..tostring(x).." continued "..tostring(y));break end
  until not x and not y
  return false
end

function Run:drain()
  local game,ev=self.game,self.ev
  for _=1,4000 do
    if game.pressing then Choices.update(game,1) end
    game.fade=nil -- the display's own fade, which only Game4:step advances
    if game.dialog then
      game.textTime=1e7
      local no=game.prompt and not game.pages[1] and (self.refuse[ev.id] or self.refuse[self.p.map..":"..ev.id])
      game:advance(no and "x" or "z")
    elseif game.list then
      local at=self.choose and self.choose(self,game.list) or self.menu and self:serve(game.list)
      if at then
        game.list.cursor=at
        game:action("z")
      else game:action(game.list.must and "z" or "x") end
    elseif game.menu then
      if game.menu.limit then self.amount(self,game.menu)
      else self.menu(self,game.menu) end
    elseif game.pc then
      if game.pc.update then game.pc:update(0.2) end
      if game.pc then game.pc:action(self.pc and self.pc(self,game.pc)
        or (self.refuse[ev.id] or game.pc.mode=="kurt") and "x" or "z") end
    elseif ev.thread or ev.checkFrame then ev:update(self.dt or 100)
    else return self end
  end
  error("Event did not finish on map "..self.p.map..", script "..tostring(ev.id))
end

-- At a counter: BUY, and SEE YA! once back from the goods.
function Run:serve(list)
  if list.items[1].text~=self.game.dialogue:message(191,321) then return end
  self.served=not self.served
  return self.served and 1 or 3
end

-- One input. Returns false if nothing moved.
function Run:press(dir)
  local game=self.game
  local map,x,z=self.p.map,self.p.x,self.p.z
  if game.motion then game:updateMotion(5) end -- the partner may still be on its way into the Ball
  game:walk(dir)
  if game.motion then game:updateMotion(5) end
  self:drain()
  return self.p.map~=map or self.p.x~=x or self.p.z~=z
end

function Run:at(map,x,z)
  local p=self.p
  return p.map==map and p.x==x and p.z==z
end

-- The route a careful player takes, around every trigger on this map that
-- would fire. The destination itself may be one.
function Run:careful(map,x,z)
  local w,p,step=self.w,self.p,World.step
  function w.step(...)
    local d,reason=step(...)
    if d and d.map==p.map and not (d.x==x and d.z==z) then
      for _,t in ipairs(self.ev.data.tiles) do
        if d.x>=t.x and d.x<t.x2 and d.z>=t.z and d.z<t.z2 and self:var(t.var)==t.value then return end
      end
    end
    return d,reason
  end
  local ok,list=pcall(route,w,p,{map=map,x=x,z=z},p.starter)
  w.step=nil
  return assert(ok and list,list)
end

-- Walk to a tile, taking another route after every interruption. face
-- turns in that direction at the end and talks. A blackout ends the walk.
function Run:walk(map,x,z,face,careful)
  local blackouts=self.blackouts
  for _=1,24 do
    if self:at(map,x,z) then break end
    for _,dir in ipairs(careful and self:careful(map,x,z)
        or route(self.w,self.p,{map=map,x=x,z=z},self.p.starter)) do
      local before={self.p.map,self.p.x,self.p.z}
      local d=self.w:step(before[1],before[2],before[3],dir,self.p.starter,self.p.liftUp)
      self:press(dir)
      if self.blackouts~=blackouts then return false end
      if not d or self.p.map~=d.map or self.p.x~=d.x or self.p.z~=d.z then break end
    end
  end
  assert(self:at(map,x,z),("Missed %d %d,%d: at %d %d,%d"):format(map,x,z,self.p.map,self.p.x,self.p.z))
  if face then self:talk(face) end
  return self.blackouts==blackouts and self
end
function Run:reaches(map,x,z)
  return (pcall(route,self.w,self.p,{map=map,x=x,z=z},self.p.starter))
end

function Run:talk(face)
  if face then self.p.dir=face end
  self.game:talk()
  return self:drain()
end

function Run:flag(id) return self.p.flags[tostring(id)]==true end
function Run:var(id) return self.p.vars[tostring(id)] or 0 end
function Run:count(id) return self.p.inventory[tostring(id)] or 0 end
-- Whether a person can be seen. An invisible one (op 375) is still there.
function Run:shown(id)
  local o=self.w:object(self.p.map,id)
  if o.unseen then return false end
  for _,other in ipairs(self.w:objects(self.p.map)) do if other==o then return true end end
  return false
end

return Run
