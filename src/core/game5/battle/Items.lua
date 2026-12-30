-- Battle items, overlay 93 0x021cb730. The Bag's pockets are bits of the item's record.
local bit=require("bit")
local Inventory=require("src.core.game5.Inventory")
local Balls=require("src.core.game5.battle.Balls")
local Rules=require("src.core.game5.battle.Rules")
local Friendship=require("src.core.game5.Friendship")
local DSMechanics=require("src.mods.DSMechanics")
local DSStatus=require("src.mods.DSStatus")
local Items={}
local floor,min=math.floor,math.min

-- HP and PP, status, Poké Balls, battle items.
local pockets={4,8,1,2}
local listed={1,3,2,4}

function Items.within(cart,id,pocket)
  local info=Inventory.info(cart,id)
  local function native(n)
    for i,at in ipairs(listed) do if at==n then return bit.band(info.battle,pockets[i])~=0 end end
  end
  local own=DSMechanics.listed(id,listed[pocket],native)
  if own~=nil then return own end
  return native(listed[pocket])
end

function Items.lists(cart,p)
  local out={{},{},{},{}}
  for _,id in ipairs(Inventory.list(cart,p)) do
    for i=1,4 do if Items.within(cart,id,i) then table.insert(out[i],id) end end
  end
  return out
end

-- Everything but the Poké Balls.
function Items.list(b)
  local out,seen={},{}
  for i,pocket in ipairs(Items.lists(b.cart,b.p)) do
    for _,id in ipairs(pocket) do
      if i~=3 and not seen[id] and not Balls.valid(id) then
        seen[id]=true
        out[#out+1]=id
      end
    end
  end
  return out
end

local function own(id)
  local record=DSMechanics.itemEffect(id)
  return record and record.battle~=false and record or nil
end

-- 1 a Poké Ball, 2 for a Pokémon, 3 an escape.
function Items.kind(b,id)
  local record=own(id)
  if record then return record.needsTarget and 2 or 0 end
  if Balls.valid(id) or b.dream and id==Balls.item(Balls.dream) then return 1 end
  return Inventory.info(b.cart,id).use==3 and 3 or 2
end

function Items.needsMove(b,id)
  return not own(id) and Inventory.info(b.cart,id).singlePP==true
end

function Items.out(b,mon)
  if b.lanes and b.lanes[mon] then return true end
  return b.format==0 and mon==b.hero
end

local cures={{2,{[5]=true,[6]=true},246},{4,{[4]=true},264},{16,{[1]=true},279},{8,{[3]=true},294},{1,{[2]=true},312}}

-- With try nothing changes. Returns whether the item does anything.
function Items.effects(b,id,mon,slot,try)
  if mon.egg then return false end
  local info,done=Inventory.info(b.cart,id),false
  local stages=Items.out(b,mon) and mon.hp>0 and b.stages[mon]
  local function tell(line,effect) b:say(b:msg(14,line,b:label(mon)),effect) end
  for _,row in ipairs(cures) do
    if mon.hp>0 and bit.band(info.cure or 0,row[1])~=0 and row[2][mon.status] then
      done=true
      if not try then
        mon.status,mon.sleepTurns=nil,nil
        DSStatus.cure(mon)
        if b.stages[mon] then b.stages[mon].toxic=nil end
        tell(row[3])
      end
    end
  end
  if stages and bit.band(info.cure or 0,32)~=0 and stages.confused then
    done=true
    if not try then
      stages.confused=nil
      tell(351)
    end
  end
  for which,amount in ipairs(info.boosts or {}) do
    if stages and amount>0 and Rules.room(b,mon,which,amount) then
      done=true
      if not try then Rules.change(b,mon,mon,which,amount) end
    end
  end
  if stages and info.focus and not stages.focus then
    done=true
    if not try then
      stages.focus=true
      tell(1041)
    end
  end
  if stages and info.mist and not Rules.side(b,mon).mist then
    done=true
    if not try then
      Rules.side(b,mon).mist=5
      b:say(b:msg(15,136))
    end
  end
  if (info.hp or 0)>0 and (mon.hp==0)==info.revive and mon.hp<mon.maxHp then
    done=true
    if not try then
      local old,hp=mon.hp,info.hp
      if hp==255 then hp=mon.maxHp
      elseif hp>=253 then hp=math.max(1,floor(mon.maxHp/(hp==254 and 2 or 4))) end
      mon.hp=min(mon.maxHp,old+hp)
      if old==0 then tell(3)
      else tell(387,Items.out(b,mon) and {kind="heal",target=mon,old=old} or nil) end
    end
  end
  if (info.pp or 0)>0 then
    local restored
    for i,move in ipairs(mon.moves) do
      if (not info.singlePP or not slot or i==slot) and move.pp<b.data:pp(move) then
        restored=move
        if not try then move.pp=min(b.data:pp(move),move.pp+info.pp) end
      end
    end
    if restored then
      done=true
      if not try then
        if info.singlePP then b:say(b:msg(14,390,b:label(mon),b:move(restored.id).name))
        else tell(393) end
      end
    end
  end
  return done
end

function Items.useful(b,id,mon,slot)
  local record=own(id)
  if record then return true end
  return Items.effects(b,id,mon,slot,true)
end

local function reserved(b,id)
  local held=b.reserved and b.reserved.items
  return held and held[id] or 0
end

function Items.left(b,id)
  if b.dream and id==Balls.item(Balls.dream) then return 1 end
  return Inventory.count(b.p,id)-reserved(b,id)
end

function Items.reserve(b,id,n)
  if not b.reserved then return end
  b.reserved.items=b.reserved.items or {}
  b.reserved.items[id]=reserved(b,id)+n
end

-- Bank 17 lines that keep an item in the Bag, or nil when it can be used.
function Items.refused(b,id)
  local kind=Items.kind(b,id)
  if kind==3 and b.kind~="wild" then return 50 end
  if kind~=1 or b.trainer then return end
  if b.enemies and #b.enemies>1 then return 44 end
  if not b:captureRoom() then return 45 end
  local stages=b.stages[b.foe]
  if stages and stages.hidden then return 47 end
end

-- Runs a command that has been chosen. Returns "run" after an escape.
function Items.act(b,action)
  local id,mon=action.used,action.target
  if Inventory.count(b.p,id)<1 then return end
  b:say(b:msg(15,33,b.p.name,b:msg(54,id)))
  if Items.kind(b,id)==3 then
    Inventory.remove(b.p,id,1)
    b:say(b:msg(15,72),{kind="run"})
    return "run"
  end
  if not Items.effects(b,id,mon,action.move,true) then
    b:say(b:msg(15,68))
    return
  end
  Inventory.remove(b.p,id,1)
  Items.effects(b,id,mon,action.move)
  local now=Friendship.of(b.game,mon)
  local gain=Inventory.info(b.cart,id).friendship[now<100 and 1 or now<200 and 2 or 3] or 0
  if gain~=0 then Friendship.change(b.game,mon,"item",gain) end
end

local function place(b,mon)
  for i,member in ipairs(b.p.party) do if member==mon then return i end end
  return 1
end

-- The Bag, then the Pokémon and its move. Returns the item, its target and the move.
function Items.pick(b,source)
  while true do
    local id=b:choose("bag",1)
    if not id then return end
    if Items.kind(b,id)~=2 then return id end
    local at,used=place(b,source),nil
    local function refused(i,slot)
      local mon=b.p.party[i]
      if not Items.useful(b,id,mon) or mon.egg or slot and not Items.useful(b,id,mon,slot) then return b:msg(18,91) end
    end
    repeat
      b.targeting=refused
      local i=b:choose("party",#b.p.party,at)
      b.targeting=nil
      if not i then break end
      at=i
      local mon=b.p.party[i]
      if not Items.useful(b,id,mon) or mon.egg then b:say(b:msg(18,91))
      elseif Items.needsMove(b,id) then
        b.learning,b.targeting=mon,refused
        local move=b:choose("restore",#mon.moves)
        b.learning,b.targeting=nil,nil
        if move and Items.useful(b,id,mon,move) then used={id,mon,move}
        elseif move then b:say(b:msg(18,91)) end
      else used={id,mon} end
    until used
    if used then return unpack(used) end
  end
end

return Items
