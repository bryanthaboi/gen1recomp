-- Each evolution record holds up to seven (method, argument, target)
-- triples. Only evaluate the methods triggered by the current action.
local Species = require("src.core.game5.Species")
local Binary=require("src.import.gen5.Binary")
local Clock=require("src.core.game5.Clock")
local Party=require("src.core.game5.Party")
local DSHooks=require("src.mods.DSHooks")
local DSMechanics=require("src.mods.DSMechanics")
local Identity=require("src.core.game5.Identity")
local Progression={}

function Progression.hidden(data,id)
  local machines=Binary.reader(data.cart:member("menu_tables",1))
  for i=92,97 do if id==machines.u16(2*i) then return true end end
  return false
end

function Progression.learn(data,mon,id,slot)
  if type(id)~="number" or id%1~=0 or id<1 or id>559 then return false,"Invalid move." end
  for _,move in ipairs(mon.moves) do
    if move.id==id then return false,"Already knows this move." end
  end
  if #mon.moves<4 then slot=#mon.moves+1
  elseif not mon.moves[slot] then return false,"Choose a move to forget."
  else
    if Progression.hidden(data,mon.moves[slot].id) then return false,"HM moves can't be forgotten here." end
  end
  mon.moves[slot]={id=id,pp=data:move(id).pp}
  DSHooks.learned(data.game,mon,id)
  return true,"Learned "..data:move(id).name.."!"
end

local function ready(data,p,m,c,method,arg)
  if c.item then
    return c.item==arg and (method==8 or method==17 and m.gender==0 or method==18 and m.gender==1)
  end
  if m.item==229 and m.id~=64 then return false end
  if c.trade then
    return method==5 or method==6 and m.item==arg or method==7 and
      (m.id==588 and c.partner==616 or m.id==616 and c.partner==588)
  end
  if not c.level then return false end
  local old=m.level>=arg
  if method<=3 or method==19 or method==20 then
    local hour=c.hour or Clock.date(p).hour
    local night=hour<4 or hour>=20
    if method>=19 then return arg==m.item and night==(method==20) end
    return (m.friendship or 0)>=220 and (method==1 or night==(method==3))
  elseif method==4 or method==14 then return old
  elseif method>=9 and method<=11 then
    local a,b=data:stat(m,2),data:stat(m,3)
    return old and (method==9 and a>b or method==10 and a==b or method==11 and a<b)
  elseif method==12 or method==13 then
    return old and (math.floor((m.pid or m.iv)/65536)%10<5)==(method==12)
  elseif method==16 then return (m.beauty or 0)>=arg
  elseif method==21 or method==22 then
    for _,entry in ipairs(method==21 and m.moves or p.party) do
      if entry.id==arg then return true end
    end
  elseif method==23 or method==24 then return old and m.gender==method-23
  elseif method>=25 and method<=27 then return c.locationMethod==method end
end

function Progression.refresh(data,mon)
  local max=data:stat(mon,1)
  mon.hp=mon.hp==0 and 0 or math.max(1,mon.hp+max-mon.maxHp)
  mon.maxHp=max
end

-- ARM9 0x02017988.
function Progression.reform(data,p,mon,form)
  if (mon.form or 0)==form then return end
  mon.form,mon.ability=form~=0 and form or nil,nil
  Progression.refresh(data,mon)
  if p then Party.register(p,mon) end
end

-- Shaymin leaves Sky Forme when night begins, overlay 10 0x0216a298, when
-- it is frozen, overlay 93 0x021c29c2, and in the Day Care or a Box,
-- overlay 21 0x021b67ec and overlay 135 0x021f62ea.
function Progression.land(data,mon)
  if mon.id~=492 or mon.form~=1 then return false end
  Progression.reform(data,nil,mon,0)
  return true
end

-- Overlay 91 0x021bdcc0.
function Progression.bloom(g,mon)
  if mon.id~=492 or mon.egg or (mon.form or 0)~=0 or mon.fateful~=true or mon.status==3
    or Clock.period(g)>=3 then return false end
  Progression.reform(g.battle.data,g.player,mon,1)
  return true
end

local function newMoves(data,mon)
  for _,row in ipairs(data:personal(mon.id).learn) do
    if row.level==mon.level and #mon.moves<4 then Progression.learn(data,mon,row.id) end
  end
end

function Progression.check(game,mon,method,param,trigger)
  local item=trigger.item
  if type(item)=="string" then item=require("src.world.game5.Records").number(game,"item",item) end
  return ready(game.battle.data,game.player,mon,{item=item,trade=trigger.kind=="trade",level=trigger.kind=="levelup"},method,param or 0)
end

local function copy(value)
  if type(value)~="table" then return value end
  local out={}
  for k,v in pairs(value) do out[k]=copy(v) end
  return out
end

-- What the Pokémon would become, or nothing.
function Progression.target(data,p,mon,context)
  local kept=not context.item and mon.item==229 and mon.id~=64
  local r=Binary.reader(data.cart:member("a/0/1/9",mon.id))
  local trigger=context.item and "item" or context.trade and "trade" or "level"
  for at=0,36,6 do
    local method,arg,target=r.u16(at),r.u16(at+2),r.u16(at+4)
    if method~=0 and Species.known(target) and DSMechanics.evolves(data.game,mon,method,arg,target,trigger,context.item,
        function() return ready(data,p,mon,context,method,arg) end,kept) then
      return {id=target,method=method,trigger=trigger}
    end
  end
end

-- ARM9 0x02017900.
function Progression.transform(data,p,mon,found)
  local old,method=mon.id,found.method
  local species=data:personal(found.id)
  mon.id,mon.ability=found.id,nil
  if mon.form and mon.form>=(species.forms or 1) then mon.form=nil end
  species=data:personal(found.id,mon.form)
  if mon.pid then mon.abilitySlot=Identity.slot(species,mon.pid,mon.abilitySlot==3) end
  if method==6 or method==19 or method==20 then mon.item=nil end
  Progression.refresh(data,mon)
  Party.register(p,mon)
  DSHooks.evolved(data.game,mon,old,found.trigger)
  -- ov195 0x022056e8 runs before the new moves.
  if method==14 and #p.party<6 and p.balls>0 then
    local other=copy(mon)
    other.id,other.form,other.gender,other.ball=292,nil,nil,4
    other.item,other.nickname,other.status,other.sleepTurns=nil,nil,nil,nil
    other.abilitySlot=Identity.slot(data:personal(292),other.pid,mon.abilitySlot==3)
    Progression.refresh(data,other)
    other.hp=other.maxHp
    p.balls=p.balls-1
    p.party[#p.party+1]=other
    Party.register(p,other)
  end
  return old
end

function Progression.evolve(data,p,mon,context)
  local found=Progression.target(data,p,mon,context)
  if not found then return false,"It won't have any effect." end
  local old=Progression.transform(data,p,mon,found)
  newMoves(data,mon)
  return true,old
end

-- With later the caller shows the new moves and the evolution.
function Progression.level(data,p,mon,later)
  if mon.level>=100 then return false,"Already at level 100." end
  mon.level=mon.level+1
  mon.exp=data:personal(mon.id).exp[mon.level]
  Progression.refresh(data,mon)
  local learnable={}
  for _,row in ipairs(data:personal(mon.id).learn) do
    if row.level==mon.level then learnable[#learnable+1]=row.id end
  end
  DSHooks.leveled(data.game,mon,mon.level-1,learnable)
  local changed
  if not later then
    newMoves(data,mon)
    changed=Progression.evolve(data,p,mon,{level=true})
  end
  local name=data:personal(mon.id).name
  return true,changed and "Evolved into "..name.."!"
    or require("src.core.game5.Inventory").say(data,157,mon.nickname or name,mon.level)
end

return Progression
