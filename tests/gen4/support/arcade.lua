-- For tests of the Battle Arcade: its board is played while a run
-- (support/frontier.lua) goes through the scripts. Arcade.want(board) names
-- the event that is to come: the panels are then all filled with it. Without
-- it whatever the board holds may come. Arcade.press(board) says whether to
-- press the button in this frame, and is asked while the cursor runs.
local F=require("tests.gen4.support.frontier")
local Board=require("src.core.game4.frontier.ArcadeBoard")
local Arcade={boards={},at={14,6,"up"}}

local new=Board.new
function Board.new(app,challenge)
  local self=new(app,challenge)
  Arcade.boards[#Arcade.boards+1]=self
  self.challenge=challenge
  self.before={speed=challenge.speed,random=challenge.random,gain=challenge.gain,streak=challenge.streak,items={}}
  for i,one in ipairs(challenge.party) do self.before.items[i]=one.item or 0 end
  local step=self.frame
  function self.frame()
    assert(self.time<2000,"The board did not finish")
    local want=Arcade.want and Arcade.want(self)
    if want and self.panels then for i=0,15 do self.panels[i]=want end end
    local now=self.running and not self.stopped and (not Arcade.press or Arcade.press(self))
    return step(self,now and {a=true} or {})
  end
  return self
end

-- A run at the desk. kind is SINGLE or DOUBLE.
function Arcade.run(cart,p,kind)
  local run=F.run(cart,p)
  Arcade.boards={}
  function run.choose(_,list)
    for i,item in ipairs(list.items) do if item.text:find(kind or "SINGLE",1,true) then return i end end
    return #list.items
  end
  function run:desk() return self:go(278,unpack(Arcade.at)) end
  return run
end
function Arcade.heard(run,words)
  for i,text in ipairs(run.heard) do if text:gsub("%s+"," "):find(words,1,true) then return i end end
end
return Arcade
