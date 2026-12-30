-- Overlay 21 +2ea34.
local Party=require("src.core.game5.Party")
local Storage=require("src.core.game5.Storage")
local Final={}

local function castle(s)
  assert(s.member==556,"unsupported encounter script")
  return s.g.player
end

-- Overlay 21 +2ea34 checks species (Reshiram 643 in Black, Zekrom 644 in
-- White), original trainer and egg status. Ordinary local captures do not
-- need a separate original trainer field.
local function dragonSpecies(g)
  local v=g and (g.version or g.cart and g.cart.version) or "black"
  return v=="white" and 644 or 643
end

local function eligible(p,mon,species)
  return mon and mon.id==species and not mon.egg and require("src.core.game5.Identity").own(p,mon)
end

local function partySlot(p,species)
  for i,mon in ipairs(p.party) do
    if eligible(p,mon,species) then return i end
  end
end

-- 245(0) asks whether the dragon is already in the party. The script
-- offers the box swap only after the catch and two confirmations. Use
-- the actual capture slot, so an older boxed Pokémon cannot be taken.
local function arrange(s)
  local p=castle(s)
  local species=dragonSpecies(s.g)
  local mode,key=s:value(),s:word()
  local slot=partySlot(p,species)
  if mode==0 then return s:write(key,slot and 1 or 0) end
  if mode==2 then
    local battle=s.g.battle
    local box,index=battle.captureBox,battle.captureSlot
    local caught=box and p.boxes[box] and p.boxes[box][index]
    assert(not slot and s.result=="caught" and caught==battle.foe and eligible(p,caught,species),
      "missing boxed encounter")
    slot=s:read(key)+1
    assert(p.party[slot],"invalid replacement")
    assert(Storage.move(p,box,index,0,slot))
  else
    assert(mode==1,"unsupported party arrangement")
  end
  -- The script heals the party after this exchange.
  if slot and slot~=1 then assert(Party.swap(p,slot,1)) end
end

function Final.install(C)
  C[0x245]=arrange
end

return Final
