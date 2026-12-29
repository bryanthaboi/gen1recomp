-- script member 886, overlay 21 +0x2ecdc
local MysteryGift=require("src.core.game5.MysteryGift")
local Delivery={}

local function deliveryman(s)
  for _,obj in ipairs(s.zone and s.zone.list or {}) do
    if obj.script==10397 then return obj.id end
  end
end

local function gift(s) return assert(MysteryGift.next(s.g.player),"no gift to deliver") end

local function names(s,card)
  s.slots[0]=s.g.player.name
  s.slots[1]=card.kind==1 and s.g.battle:name(card.species,card.form) or s.g.text:get(54,card.item)
end

local modes={
  [0]=function(s) return MysteryGift.next(s.g.player) and 1 or 0 end,
  function(s) return MysteryGift.room(s.g.player,gift(s)) and 1 or 0 end,
  -- overlay 21 +0x2f088, +0x2f138
  function(s)
    local card=gift(s)
    names(s,card)
    return card.kind==2 and 7 or card.egg and 11 or 5
  end,
  function(s)
    local card=gift(s)
    names(s,card)
    return card.kind==2 and 8 or 6
  end,
  function(s)
    assert(MysteryGift.give(s.g.battle.data,s.g.player),"gift not delivered")
    return 0
  end,
  function(s) return assert(deliveryman(s),"missing delivery actor") end,
  function(s) return deliveryman(s) and not s.g.player.flags[0x291] and 1 or 0 end,
  -- overlay 21 +0x2f05c, +0x2f120
  function(s)
    local card=gift(s)
    if card.kind==1 then return card.egg and 2 or 1 end
    s:write(0x8008,card.item)
    return MysteryGift.isPass(card) and 4 or 3
  end,
}

-- script member 886 +0x3a
function Delivery.continue(g)
  local p=g.player
  if deliveryman({zone=g.field:zone(p.map)}) then p.flags[0x291]=not MysteryGift.next(p) or nil end
end

function Delivery.install(C)
  C[0x1ee]=function(s)
    local mode,dest=s:word(),s:word()
    s:write(dest,assert(modes[mode],"unsupported delivery command "..mode)(s))
  end
end

return Delivery
