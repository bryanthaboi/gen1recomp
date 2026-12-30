-- For tests of the Battle Hall: its board is played with the pad while a run
-- (support/frontier.lua) goes through the scripts. Hall.pick(board) names the
-- cell to choose, from 0. Without it the first one that is open is taken.
local F=require("tests.gen4.support.frontier")
local Board=require("src.core.game4.frontier.HallBoard")
local Hall={screens={}}

function Hall.open(board)
  for i=0,16 do if board.ranks[i]<10 then return i end end
end

-- Which way to a cell: along the rows first, never over the button.
local function key(self)
  if self.prompt then return "a" end
  local to=self.met and 19 or self.plan
  local at=self.cursor
  if at==to then return "a" end
  if at==17 or at==18 then return "up" end
  if at%4~=to%4 then
    if at>=16 then return "up" end
    return at%4<to%4 and "right" or "left"
  end
  return at<to and "down" or "up"
end

local new=Board.new
function Board.new(app,challenge)
  local self=new(app,challenge)
  self.plan=(Hall.pick or Hall.open)(self) or Hall.open(self)
  Hall.screens[#Hall.screens+1]=self
  local step=self.frame
  function self.frame()
    assert(self.time<3000,"The board did not finish")
    return step(self,(self.ready or self.prompt or self.words) and self.time%2==0 and {[self.words and "a" or key(self)]=true} or {})
  end
  return self
end

-- A run at the desk. kind is SINGLE or DOUBLE.
function Hall.run(cart,p,kind)
  local run=F.run(cart,p)
  function run.choose(_,list)
    for i,item in ipairs(list.items) do if item.text:find(kind or "SINGLE",1,true) then return i end end
    return #list.items
  end
  function run:desk() return self:go(276,7,9,"left") end
  return run
end
function Hall.heard(run,words)
  for i,text in ipairs(run.heard) do if text:gsub("%s+"," "):find(words,1,true) then return i end end
end
return Hall
