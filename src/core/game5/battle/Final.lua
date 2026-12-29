-- Castle battle commands. The field script owns the retry, healing,
-- story flags and trainers. The battle engine already stores each catch.
local Party=require("src.core.game5.Party")
local Storage=require("src.core.game5.Storage")
local Final={}

local function castle(s)
  assert(s.member==556,"unsupported encounter script")
  return s.g.player
end

-- Overlay 21 +2ea34 checks species, original trainer and egg status.
-- Ordinary local captures do not need a separate original trainer field.
local function eligible(p,mon)
  return mon and mon.id==643 and not mon.egg and (not mon.otId or mon.otId==p.trainerId)
end

local function partySlot(p)
  for i,mon in ipairs(p.party) do
    if eligible(p,mon) then return i end
  end
end

local function encounter(s)
  castle(s)
  local species,level,flags=s:value(),s:value(),s:value()
  assert(species==643 and level==50 and flags==0x111,"unsupported castle encounter")
  s.result=s.g:fight("wild",{species=species,level=level,inside=true})
  assert(s.result=="caught" or s.result=="win" or s.result=="run" or s.result=="lose",
    "missing encounter result")
end

local function selectMember(s)
  local p=castle(s)
  local accepted,dest,mode=s:word(),s:word(),s:value()
  assert(mode==0,"unsupported party selection")
  local rows={}
  for i,mon in ipairs(p.party) do
    rows[i]=s.g.battle:label(mon).."  Lv. "..mon.level
  end
  local index=require("src.core.game5.menu.Services").choose(s.g,"Pokémon",rows)
  if index then
    assert(p.party[index],"missing party member")
    s:write(dest,index-1)
  end
  s:write(accepted,index and 1 or 0)
end

-- 245(0) asks whether the dragon is already in the party. The script
-- offers the box swap only after the catch and two confirmations. Use
-- the actual capture slot, so an older boxed Pokémon cannot be taken.
local function arrange(s)
  local p=castle(s)
  local mode,key=s:value(),s:word()
  local slot=partySlot(p)
  if mode==0 then return s:write(key,slot and 1 or 0) end
  if mode==2 then
    local battle=s.g.battle
    local box,index=battle.captureBox,battle.captureSlot
    local caught=box and p.boxes[box] and p.boxes[box][index]
    assert(not slot and s.result=="caught" and caught==battle.foe and eligible(p,caught),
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
  C[0x178]=encounter
  C[0x179]=function(s)
    castle(s)
    assert(s.result and s.result~="lose","missing encounter return")
    C[0x8e](s)
  end
  C[0x17a]=function(s)
    castle(s)
    C[0x8c](s)
  end
  C[0x17b]=function(s)
    castle(s)
    assert(s.result,"missing encounter")
    s:write(s:word(),s.result=="lose" and 0 or 1)
  end
  C[0x17c]=function(s)
    castle(s)
    -- Overlay 10 +19e6c maps the battle result to a script value.
    local status=({caught=0,run=1,win=2})[s.result]
    s:write(s:word(),assert(status,"missing encounter outcome"))
  end
  C[0x121]=function(s)
    local p=castle(s)
    local dest,mode=s:word(),s:value()
    assert(mode==5,"unsupported box query")
    local free=Storage.boxes*Storage.slots
    for _,box in pairs(p.boxes) do
      for _ in pairs(box) do free=free-1 end
    end
    s:write(dest,free)
  end
  C[0x107]=selectMember
  C[0x54]=function(s)
    local p=castle(s)
    local key,index=s:byte(),s:value()+1
    s.slots[key]=s.g.battle:label(assert(p.party[index],"missing party member"))
  end
  C[0x245]=arrange
end

return Final
