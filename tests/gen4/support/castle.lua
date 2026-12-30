-- For tests of the Battle Castle: its two screens are played with the pad
-- while a run (support/frontier.lua) goes through the scripts. Castle.party
-- and Castle.foes hold what is done there, as a list of steps or a function
-- of the screen that gives one: "a", "b", "left" and so on are keys, {x,y} is
-- a tap, a number points at that Pokémon (3 is EXIT), and a function looks at
-- the screen. Whoever has no steps left goes out.
local F=require("tests.gen4.support.frontier")
local Party=require("src.core.game4.frontier.CastleParty")
local Foes=require("src.core.game4.frontier.CastleFoes")
local Castle={screens={}}
local at={6,9,"left"}

local function key(self)
  local step=self.plan[1]
  if step==nil then return (self.at==3 and self.prompt) and {a=true} or {b=true} end
  if type(step)=="function" then
    table.remove(self.plan,1)
    step(self)
    return {}
  end
  if type(step)=="number" then
    if self.at==step then
      table.remove(self.plan,1)
      return {}
    end
    return {[step==3 and "down" or self.at==3 and "up" or "right"]=true}
  end
  table.remove(self.plan,1)
  if type(step)=="table" then return {touch=step} end
  return {[step]=true}
end

-- Keys come far enough apart for all that blinks to be over.
function Castle.play(self,plan)
  self.plan={}
  for i,step in ipairs(plan or {}) do self.plan[i]=step end
  local step=self.frame
  function self.frame()
    assert(self.time<20000,"The Castle's screen did not finish")
    local busy=self.sparks[1] and self.time-self.sparks[#self.sparks].since<60
    return step(self,self.time>30 and self.time%40==0 and not busy and key(self) or {})
  end
  return self
end
for name,class in pairs({party=Party,foes=Foes}) do
  local new=class.new
  class.new=function(app,challenge)
    local self=new(app,challenge)
    local plan=Castle[name]
    if type(plan)=="function" then plan=plan(self) end
    Castle.screens[#Castle.screens+1]=self
    return Castle.play(self,plan)
  end
end

-- A run at the desk. kind is SINGLE or DOUBLE. What is chosen in the
-- Castle's own menus is up to Castle.pick(run,lines), from the words of a row.
function Castle.run(cart,p,kind)
  local run=F.run(cart,p)
  Castle.pick,Castle.party,Castle.foes,Castle.screens=nil,nil,nil,{}
  function run.choose(_,list)
    for i,item in ipairs(list.items) do if item.text:find(kind or "SINGLE",1,true) then return i end end
    return #list.items
  end
  function run.pick(_,_,lines)
    local wanted=Castle.pick and Castle.pick(run,lines)
    if type(wanted)=="number" then return wanted end
    for i,text in ipairs(lines) do if text==wanted then return i-1 end end
    for i,text in ipairs(lines) do if text=="BATTLE" then return i-1 end end
    return 0
  end
  function run:desk() return self:go(277,unpack(at)) end
  return run
end
function Castle.heard(run,words)
  for i,text in ipairs(run.heard) do if text:gsub("%s+"," "):find(words,1,true) then return i end end
end
return Castle
