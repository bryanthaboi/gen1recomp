-- An opposing trainer who steps in to say something: once the battle is over,
-- or about the last Pokémon that is left. They stop in front of it.
-- These functions belong to every battle (see Encounter.lua).
local Animation = require("src.core.game4.battle.Animation")
local Trainer = require("src.core.game4.battle.Trainer")
local Visitor = {}
local min, max, floor = math.min, math.max, math.floor

-- Task_TrainerSlideIn and Task_TrainerSlideOut: five pixels a tick, from
-- beyond the right edge to 224 and back until nothing is seen any more.
local from, stand, away, speed = 336, 224, 296, 5
local arrives, leaves = math.ceil((from-stand)/speed), math.ceil((away-stand)/speed)

-- who is 2 for the second of two trainers.
function Visitor:_visit(who,after)
  self.visitor={who=who}
  if not self.animated then return after() end
  self.phase,self.actor,self.panel,self.message,self.printer="action",nil,nil,"",nil
  Animation.pause(self,"visit",arrives)
  self.resume=after
end

function Visitor:_depart(after)
  local function gone() self.visitor=nil after() end
  if not self.animated then return gone() end
  self.phase,self.actor,self.panel,self.message,self.printer="action",nil,nil,"",nil
  Animation.pause(self,"depart",leaves)
  self.resume=gone
end

-- The lines of those who have something to say. With two of them the first
-- one makes room for the second.
function Visitor:_visits(said)
  local lines={}
  for i,row in ipairs(said) do
    if i>1 and row.who~=said[i-1].who then
      lines[#lines+1]={run=function(_,done) self:_depart(done) end}
    end
    if i==1 or row.who~=said[i-1].who then
      lines[#lines+1]={run=function(_,done) self:_visit(row.who,done) end}
    end
    lines[#lines+1]=row.text
  end
  return lines
end

-- What a trainer says about the last one: as it comes out, and once half of
-- its HP is gone (CheckTrainerMessage). Looked at when the battle begins and
-- after each turn, one of them at a time, and never in a double battle. The
-- cartridge has no words for its two other occasions, the first hit and half
-- of the HP of one that isn't the last.
function Visitor:_remark(after)
  local trainer,foe=self.trainer,self.foe
  if not trainer or self.double or self.remarked==self.turns then return false end
  self.remarked=self.turns
  if foe.hp<=0 or #self:_foeReserves()>0 then return false end
  local v,text=foe.volatile,nil
  if not v.introduced then
    text=Trainer.text(self.cart,trainer.id,15)
    v.introduced=text~=nil
  end
  if not text and not v.cornered and foe.hp<=floor(foe.maxHp/2) then
    text=Trainer.text(self.cart,trainer.id,16)
    v.cornered=text~=nil
  end
  if not text then return false end
  self:_visit(1,function()
    self:_display(text,function() self:_depart(after) end)
  end)
  return true
end

-- Where the middle of the visitor is.
function Visitor:_visitorAt()
  local a=self.anim
  local tick=a and floor(a.frame+1e-6) or 0
  if a and a.kind=="visit" then return max(stand,from-speed*tick) end
  if a and a.kind=="depart" then return min(from,stand+speed*tick) end
  return stand
end

return Visitor
