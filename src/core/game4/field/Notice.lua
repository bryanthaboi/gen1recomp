-- Messages that a script leaves open while the game works: saving, or a wait
-- for someone else. Nobody has to press a button after them. The waiting icon
-- beside them turns meanwhile (WaitingIcon_New). Boxes draws both as the "view" of
-- the running script.
local Art=require("src.core.game4.UiArt")
local Boxes=require("src.core.game4.field.Boxes")
local Input=require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Movement=require("src.core.game4.field.Movement")
local Notice={}
Notice.__index=Notice

function Notice.of(game)
  local view=Boxes.get(game,"view")
  if not view then
    view=setmetatable({},Notice)
    Boxes.set(game,"view",view)
  end
  return view
end

-- Letters each second, as Game4:step prints them.
local function speed(game)
  return Input:isDown("b") and 180 or TextSpeed(game.player.settings)
end

-- Prints a text at the player's speed and leaves it there. after(dt) goes on
-- once it is all there, until it answers true.
function Notice.print(game,text,after)
  local view=Notice.of(game)
  view.text,view.shown=text,0
  return {update=function(_,dt)
    if view.shown<#text then
      view.shown=view.shown+dt*speed(game)
      return view.shown>=#text and not after
    end
    return not after or after(dt)
  end}
end

-- Takes the message the script has just set. Only its last page stays open.
local function show(s,prompt)
  if prompt then return getmetatable(s).flush(s,prompt) end
  local text=s.pending
  if not text then return end
  s.pending,s.last=nil,text
  text=text:gsub("[\r\n\f]+$","")
  local first,last=text:match("^(.*)\r(.-)$")
  if first then coroutine.yield("text",first) end
  coroutine.yield("task",Notice.print(s.game,last or text))
end

-- From here on the script's messages stay open, until release.
function Notice.hold(s)
  s.flush=show
  s:flush()
end

function Notice.release(s)
  s.flush=nil
  local view=Boxes.get(s.game,"view")
  if view then view.text,view.icon=nil,nil end
end

-- WaitButtonOrDelay, in updates of the field.
function Notice.wait(s,ticks)
  Notice.hold(s)
  local left=ticks/Movement.rate
  coroutine.yield("task",{update=function(_,dt)
    left=left-dt
    return left<=0 or Input:wasPressed("a") or Input:wasPressed("b")
  end})
  Notice.release(s)
end

function Notice.busy(game,on) Notice.of(game).icon=on and game.time or nil end

function Notice:draw(hud,game)
  -- A message of the ordinary kind takes the same place.
  if game.dialog or not self.text then return end
  local count=math.min(#self.text,math.floor(self.shown))
  while count>0 and (self.text:byte(count+1) or 0)>=128 and self.text:byte(count+1)<192 do count=count-1 end
  hud:message(self.text:sub(1,count))
  if self.icon then
    -- Eight pictures over the right edge of the frame, 16 of 60 updates each.
    self.icons=self.icons or {}
    local index=math.floor(math.max(0,game.time-self.icon)*60/16)%8
    self.icons[index]=self.icons[index] or Art.tiles(game.cart,"a/0/3/8",23,26+(hud.frameId or 0),2,2,{first=4*index})
    love.graphics.setColor(1,1,1)
    love.graphics.draw(self.icons[index],240,168)
  end
end

return Notice
