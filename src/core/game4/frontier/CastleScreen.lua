-- What the Battle Castle's two screens have in common (battle_castle_input.c,
-- battle_castle_display.c, touchscreen_list_menu.c): three Pokémon in a row,
-- menus, questions and messages. CastleParty.lua is the player's side,
-- CastleFoes.lua the opponent's, and CastleArt.lua draws both. They run as
-- children of the Frontier's screen, a step per frame. Where there is one
-- screen it is the touch screen, and SELECT or a tap on a free spot shows the
-- other until something else is pressed.
local Dialogue = require("src.core.game4.Dialogue")
local Look = require("src.core.game4.frontier.CastleArt")
local Sound = require("src.core.game4.field.Sound")
local Screen = {EXIT=3}
Screen.__index = Screen
local floor, max = math.floor, math.max
local EXIT = Screen.EXIT
local select, confirm, opened, sparkle = 1500, 1508, 1507, 1621

-- From where a column of so many buttons starts, in tiles.
local tops={[0]=18,14,11,8,5,2,0}

-- class has run(self), which goes on until the player leaves.
function Screen.new(class,app,challenge,bank)
  local self=setmetatable({app=app,game=app.game,audio=app.game.audio,cart=app.cart,p=app.p,challenge=challenge,
    bank=bank,main="lower",light={main=-16,sub=-16},time=0,keys={},at=0,since=0,sparks={},
    text=Dialogue.new(app.cart)},class)
  self.flow=coroutine.create(function()
    self:wait(2)
    self:fade(false,3)
    self:run()
    self:fade(true,1)
    self.over=true
  end)
  return self
end

function Screen:frame(keys)
  self.time=self.time+1
  if self.other and next(keys) then
    self.other=nil
    if keys.touch or keys.select then keys={} end
  elseif keys.select and not self.game.dualScreen then self.other=true end
  self.keys=keys
  local ok,problem=coroutine.resume(self.flow)
  if not ok then error(debug.traceback(self.flow,problem),0) end
  return self.over
end

function Screen:draw(g)
  self.look=self.look or Look.new(self.cart)
  self.look:upper(g,self)
end
function Screen:lower(g)
  if not self.game.dualScreen and self.other then return self:draw(g) end
  self.look=self.look or Look.new(self.cart)
  self.look:lower(g,self)
end

-- ------- steps of the flow

function Screen:wait(frames) for _=1,frames or 1 do coroutine.yield() end end
function Screen:effect(id) Sound.effect(self,id) end

function Screen:fade(out,wait)
  for step=1,6 do
    self:wait(wait)
    local level=-floor((out and step or 6-step)*16/6)
    self.light.main,self.light.sub=level,level
  end
end

-- slots are the words in the text. nil closes the window.
function Screen:say(id,slots) self.message=id and self.text:message(self.bank,id,slots or {},true) end

local function pressed(self) return self.keys.a or self.keys.b or self.keys.touch end
-- BattleCastle_IsAdvancePressed
function Screen:advance(quiet)
  repeat self:wait() until pressed(self)
  if not quiet then self:effect(select) end
end

function Screen:tell(id,slots)
  self:say(id,slots)
  self:advance()
end

local function hit(at,x,y,x2,y2) return at and at[1]>=x and at[1]<=x2 and at[2]>=y and at[2]<=y2 end
Screen.hit=hit

-- A tap on a free spot turns to the other screen, as in the summary.
function Screen:turn() if not self.game.dualScreen then self.other=true end end

-- YesNoPrompt_HandleInput. The answer blinks.
function Screen:asks()
  local prompt={no=false,lit=true}
  self.ask=prompt
  local answer
  repeat
    self:wait()
    local keys=self.keys
    if hit(keys.touch,200,80,247,143) then answer=keys.touch[2]<112
    elseif keys.touch then self:turn()
    elseif keys.a then answer=not prompt.no
    elseif keys.b then answer=false
    elseif keys.up or keys.down then
      prompt.no=not prompt.no
      self:effect(select)
    end
  until answer~=nil
  self:effect(confirm)
  prompt.no=not answer
  for i=0,8 do
    prompt.lit=floor(i/2)%2==0
    self:wait()
  end
  self.ask=nil
  return answer
end

-- A column of buttons beside the Pokémon. items are {text,value,help}, with
-- help for the window below. Answers with the value, or nil for B or a button
-- without one. Pokémon show through as long as it is there.
function Screen:pick(items)
  local list={items={},at=1,y=tops[#items]}
  for i,item in ipairs(items) do list.items[i]=self.text:message(self.bank,item[1]) end
  self.list=list
  self:effect(select)
  local function help() if items[list.at][3] then self:say(items[list.at][3]) end end
  help()
  local chosen
  repeat
    self:wait()
    local keys=self.keys
    if keys.touch then
      for i=1,#items do
        if hit(keys.touch,144,8*list.y+24*i-16,247,8*list.y+24*i-1) then list.at,chosen=i,i end
      end
      if not chosen then self:turn() end
    elseif keys.b then
      self:effect(select)
      self.list=nil
      return
    elseif keys.a then chosen=list.at
    elseif keys.up or keys.down then
      list.at=(list.at+(keys.up and -2 or 0))%#items+1
      self:effect(select)
    end
    help()
  until chosen
  self:effect(select)
  for i=0,8 do
    list.lit=floor(max(0,i-1)/2)%2==0
    self:wait()
  end
  self:effect(select)
  self.list=nil
  return items[chosen][2]
end

-- ------- one of the three, or EXIT

function Screen:point(at)
  self.at,self.since=at,self.time
  self:effect(select)
  if self.moved then self:moved() end
end

-- BattleCastle_HandlePartyGridInput. Going up from EXIT leads back to where
-- one came from.
function Screen:choose()
  self.message,self.prompt=nil,true
  while true do
    self:wait()
    local keys,at=self.keys,self.at
    local chosen
    if keys.touch then
      for i=0,2 do if hit(keys.touch,32+64*i,32,95+64*i,79) then chosen=i end end
      if hit(keys.touch,200,152,247,175) then chosen=EXIT end
      if chosen then
        self.from=nil
        self:point(chosen)
      else self:turn() end
    elseif keys.up then
      if at==EXIT then
        self:point(self.from or 0)
        self.from=nil
      end
    elseif keys.down then
      if at~=EXIT then
        self.from=at
        self:point(EXIT)
      end
    elseif keys.left or keys.right then
      if at~=EXIT then self:point((at+(keys.left and 2 or 1))%3) end
    elseif keys.a then chosen=at
    elseif keys.b and at~=EXIT then
      self.from=at
      self:point(EXIT)
    end
    if chosen==EXIT then self:effect(select) end
    if chosen then
      self.prompt=false
      return chosen
    end
  end
end

-- Until the player leaves. open(self) is what a Pokémon's menu does.
function Screen:run()
  while self:choose()~=EXIT do
    self:open()
    self:wait()
  end
end

-- ------- pictures that run once

function Screen:spark(seq,x,y) self.sparks[#self.sparks+1]={seq=seq,x=x,y=y,since=self.time} end
-- Until it is over.
function Screen:sparkle(seq,x,y)
  self:spark(seq,x,y)
  local spark=self.sparks[#self.sparks]
  self.frames=self.frames or Look.frames(self.cart)
  repeat
    self:wait()
    local _,over=self.frames.frame(seq,(self.time-spark.since)/2)
  until over
  table.remove(self.sparks)
end
-- BattleCastleSprite_ShowMenuOpenEffect
function Screen:grown(x,y)
  self.sparks={}
  self:spark(11,x,y)
  self:effect(opened)
  self:effect(sparkle)
end

return Screen
