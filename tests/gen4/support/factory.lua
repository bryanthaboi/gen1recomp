-- For tests of the Battle Factory: its screens for renting and trading are
-- played with the pad while a run (support/frontier.lua) goes through the
-- scripts. Factory.rent holds which three to rent, Factory.trade whom to give
-- and take, or false not to. Both can be functions of the screen.
local F=require("tests.gen4.support.frontier")
local Rental=require("src.core.game4.frontier.FactoryRental")
local Factory={rent={0,1,2},trade=false,screens={}}

local function toward(self,target) return self.at==target and "a" or "right" end
local function key(self)
  if self.ask then return "a" end
  if self.kind=="rent" then
    if self.menu then return toward(self,7) end
    return toward(self,self.plan[#self.picked+1])
  end
  if not self.plan then return self.menu and "b" or self.at==3 and "a" or "b" end
  if self.kind=="give" then return toward(self,self.menu and 5 or self.plan[1]) end
  return toward(self,self.menu and 6 or self.plan[2])
end

local new=Rental.new
function Rental.new(app,challenge,trading)
  local self=new(app,challenge,trading)
  local plan,step=trading and Factory.trade,self.frame
  if not trading then plan=Factory.rent end
  if type(plan)=="function" then plan=plan(self) end
  self.plan=plan
  Factory.screens[#Factory.screens+1]=self
  function self.frame()
    assert(self.time<3000,"The rental screen did not finish")
    return step(self,self.ready and self.time%2==0 and {[key(self)]=true} or {})
  end
  return self
end

-- A run at the desk. kind is SINGLE or DOUBLE and level LEVEL 50 or OPEN.
function Factory.run(cart,p,kind,level)
  local run=F.run(cart,p)
  function run.choose(_,list)
    for i,item in ipairs(list.items) do
      if item.text:find(kind or "SINGLE",1,true) or item.text:find(level or "LEVEL 50",1,true) then return i end
    end
    return #list.items
  end
  function run:desk() return self:go(275,21,7,"up") end
  return run
end
function Factory.heard(run,words)
  for i,text in ipairs(run.heard) do if text:gsub("%s+"," "):find(words,1,true) then return i end end
end
return Factory
