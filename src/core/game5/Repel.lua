-- Field items share one remaining step count. The item parameter in
-- a/0/2/4 supplies the duration (overlay 70, 0x021b6934).
local Repel={}

function Repel.isItem(id)
  return id==76 or id==77 or id==79
end

function Repel.use(g,id)
  local p=g.player
  local Inventory=require("src.core.game5.Inventory")
  if not Repel.isItem(id) or Inventory.count(p,id)<1 then return false end
  if p.repelSteps then
    g:say(g.text:get(3,64))
    return false
  end
  local item=g.cart:member("a/0/2/4",id)
  local steps=item:byte(4)
  if item:byte(11)~=19 or not steps or steps<1 or steps>250 then return false end
  local message=g.battle:msg(3,63,p.name,g.text:get(54,id))
  if not Inventory.remove(p,id) then return false end
  p.repelSteps=steps
  g:say(message)
  return true
end

local function expired(g)
  g:say(g.text:get(263,0,true))
end

-- Overlay 21 checks for expiration before rolling an ordinary encounter.
function Repel.step(g)
  local p=g.player
  if not p.repelSteps then return false end
  if p.repelSteps>1 then
    p.repelSteps=p.repelSteps-1
    return false
  end
  p.repelSteps=nil
  g:event(expired)
  return true
end

-- Only called on a successful field rate roll. Keep accepted slots so the
-- battle cannot draw another species, level, form or partner in their place.
function Repel.allow(g,options)
  local p=g.player
  local species,found,shape=require("src.core.game5.field.Outbreak").roll(g,options)
  if not p.repelSteps then
    options.species,options.level,options.form=species,found,shape
    return true
  end
  local level
  for _,mon in ipairs(p.party) do
    if not mon.egg and mon.hp>0 then level=mon.level break end
  end
  if not level then return false end
  if species then
    options.species,options.level,options.form=species,found,shape
    return found>=level
  end
  local data=g.battle.data
  local pair=require("src.core.game5.battle.Formation").wildPair(p,options)
  options.paired=false
  -- Overlay 21, 0x021a9508 checks each candidate independently.
  for _=1,pair and 2 or 1 do
    local id,n,form
    if options.roll then id,n,form=options.roll()
    else id,n,form=data:wildSlot(math.random(100),options.area,options.method,options.season) end
    if id and n>=level then
      if options.species then
        options.second={species=id,level=n,form=form}
      else
        options.species,options.level,options.form=id,n,form
      end
    end
  end
  return options.species~=nil
end

return Repel
