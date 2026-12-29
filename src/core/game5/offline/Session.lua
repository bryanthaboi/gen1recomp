-- Local trainer cards are snapshots of a selected second adventure.
-- Never activate its slot, run its scripts or pass along its player table.
local SaveData=require("src.core.SaveData")
local Persistence=require("src.core.game5.Persistence")
local Records=require("src.core.game5.menu.Records")
local Session={}
Session.__index=Session

local function slots()
  local registry=SaveData.loadOptions().saveSlots
  local black=registry and registry.black
  if type(black)=="table" and type(black.list)=="table" then
    return black.list,black.active or black.list[1]
  end
  return {}
end

function Session.new(game,menu)
  local _,slot=slots()
  return setmetatable({game=game,menu=menu,owner=game.player,slot=slot},Session)
end

function Session:current()
  local g=self.game
  return not self.closed and not g.done and not g.leaving and g.player==self.owner
    and g.menu and g.menu.recomp==self.menu and select(2,slots())==self.slot
end

function Session:close()
  self.closed,self.peer=true,nil
end

function Session:partners()
  local list={}
  if not self:current() or not self.owner.cgear then return list end
  for _,id in ipairs(slots()) do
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
  if Persistence.missingData[err] then return nil,"Please re-import Black." end
  if not other then return nil,err=="future" and "Newer save version." or "No usable adventure." end
  if not other.cgear then return nil,"Partner needs the C-Gear." end
  local p=self.owner
  local key=p.meta and p.meta.playthroughId
  if key and other.meta and key==other.meta.playthroughId
      or p.trainerId==other.trainerId and p.name==other.name then return nil,"Same trainer." end
  self.peer={name=other.name,badges=Records.count(other.badges),
    seen=Records.count(other.seen),time=math.floor(other.playtime/60)}
  return self.peer
end

return Session
