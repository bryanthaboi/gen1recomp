-- Local trainer cards are snapshots of a selected second adventure.
-- Never activate its slot, run its scripts or pass along its player table.
local SaveData=require("src.core.SaveData")
local Persistence=require("src.core.game5.Persistence")
local Records=require("src.core.game5.menu.Records")
local Session={}
Session.__index=Session

local function slots(game)
  local registry=SaveData.loadOptions().saveSlots
  local entry=registry and registry[game.version or "black"]
  if type(entry)=="table" and type(entry.list)=="table" then
    return entry.list,entry.active or entry.list[1]
  end
  return {}
end

function Session.new(game,menu)
  local _,slot=slots(game)
  return setmetatable({game=game,menu=menu,owner=game.player,slot=slot},Session)
end

function Session:current()
  local g=self.game
  return not self.closed and not g.done and not g.leaving and g.player==self.owner
    and g.menu and g.menu.recomp==self.menu and select(2,slots(g))==self.slot
end

function Session:close()
  self.closed,self.peer=true,nil
end

function Session:partners()
  local list={}
  if not self:current() or not self.owner.cgear or self.game.gearSuspended then return list end
  for _,id in ipairs(slots(self.game)) do
    if type(id)=="string" and id:match("^slot%d+$") and id~=self.slot then
      list[#list+1]=id
    end
  end
  return list
end

function Session:connect(slot)
  self.peer=nil
  local allowed=false
  for _,id in ipairs(self:partners()) do
    if slot==id then allowed=true break end
  end
  if not allowed then return nil,"Select another adventure." end
  local other,_,_,err=Persistence.read(self.game,slot)
  if Persistence.missingData[err] then return nil,self.game.version=="white" and "Please re-import White." or "Please re-import Black." end
  if not other then return nil,err=="future" and "Newer save version." or "No usable adventure." end
  if not other.cgear then return nil,"Partner needs the C-Gear." end
  local p=self.owner
  local key=p.meta and p.meta.playthroughId
  if key and other.meta and key==other.meta.playthroughId
      or p.trainerId==other.trainerId and p.name==other.name then return nil,"Same trainer." end
  local survey=require("src.core.game5.script.CityActivities").meet(p,other)
  require("src.core.game5.script.UnityTower").meet(p,other)
  require("src.core.game5.script.Entralink").meet(self.game,other)
  self.peer={name=other.name,badges=Records.count(other.badges),survey=survey,
    seen=Records.count(other.seen),time=math.floor(other.playtime/60)}
  return self.peer
end

return Session
