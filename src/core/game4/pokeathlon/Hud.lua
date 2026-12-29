-- What every event shows around the game itself: "Start", the countdown, the
-- last seconds, "Finish" and "New record" (pokeathlon_course_flow.c).
--
--   local hud=Hud.new(ui,{event=0,start={{128,96}}})
--   in tick:  if not hud.started then if hud:begin() then ... end end
--             hud:left(ticksLeft)           with a time limit, every tick
--             if hud:finish(result) then ... end   once it is over, every tick
--   in draw:  hud:bottom()  hud:top()
-- begin is true once, when the event may start; finish once it may end.
local Save=require("src.core.game4.pokeathlon.Save")
local Hud={}
Hud.__index=Hud

-- options: event, start the places of the word "Start" on the touch screen, startTop the
-- same on the upper one, base added to the height of everything else.
function Hud.new(ui,options)
  return setmetatable({ui=ui,art=ui:hud(),base=options.base or 0,event=options.event,startAt=options.start or {},
    topAt=options.startTop or {},phase="start",timer=0,age=0,seconds=0},Hud)
end

function Hud:begin()
  self.age=self.age+1
  if self.phase=="start" then
    self.ui:effect(2202)
    self.phase,self.age="word",0
  elseif self.phase=="word" then
    local art=self.startAt[1] and self.art.start or self.topAt[1] and self.art.topStart
    if not art or art:over(0,self.age) then
      self.phase,self.timer="count",0
      self.ui:startMusic()
    end
  elseif self.phase=="count" then
    if self.timer%21==0 and self.timer<63 then
      self.ui:effect(2205)
      self.digit,self.age=self.timer/21,0
    end
    self.timer=self.timer+1
    if self.timer>63 then
      self.ui:effect(2194)
      self.phase,self.digit,self.timer,self.started="play",nil,0,true
      return true
    end
  end
  return false
end

-- The last three seconds, counted down.
function Hud:left(ticks)
  self.age=self.age+1
  local seconds=math.floor((ticks+29)/30)
  if seconds>0 and seconds<=3 then
    if seconds~=self.seconds then self.ui:effect(2199);self.seconds,self.lastAge=seconds,self.age end
    self.last=seconds
  else self.last=nil end
end

-- result() is asked for when "Finish" has been there long enough; it may show
-- the result and returns it as a number, for the record.
function Hud:finish(result)
  self.age=self.age+1
  if self.phase=="play" then
    self.last=nil
    self.ui:effect(2201)
    self.phase,self.timer,self.age="finish",0,0
  elseif self.phase=="finish" then
    self.timer=self.timer+1
    if self.timer>60 then
      self.timer,self.phase=0,"result"
      local score=result()
      if Save.beats(self.event,Save.record(self.ui.player,self.event),score) then
        self.ui:effect(2200)
        self.newRecord=self.age
      end
    end
  elseif self.phase=="result" then
    self.timer=self.timer+1
    if self.timer>120 then self.phase="over" end
  end
  return self.phase=="over"
end

function Hud:bottom()
  local art,base=self.art,self.base
  if self.phase=="word" then
    for _,at in ipairs(self.startAt) do art.start:draw(0,self.age,at[1],at[2]) end
  end
  if self.digit then art.count:draw(self.digit,self.age,128,base+96) end
  if self.last then art.last:draw(self.last+1,self.age-self.lastAge,128,base+72) end
  if self.phase=="finish" or self.phase=="result" or self.phase=="over" then
    art.count:draw(3,self.age,128,base+72)
    if self.newRecord then art.record:draw(0,self.age-self.newRecord,128,base+130) end
  end
end
function Hud:top()
  if self.phase~="word" then return end
  for _,at in ipairs(self.topAt) do self.art.topStart:draw(0,self.age,at[1],at[2]) end
end

return Hud
