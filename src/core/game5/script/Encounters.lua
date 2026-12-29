-- Overlay 10 command table 0x0217062c.
local Storage=require("src.core.game5.Storage")
local bit=require("bit")
local Encounters={}

local function encounter(s)
  local species,level,flags=s:value(),s:value(),s:value()
  assert(bit.band(flags,bit.bnot(0x1fd))==0,"unsupported encounter flags "..flags)
  local gender
  if bit.band(flags,0x20)~=0 then gender=0 elseif bit.band(flags,0x40)~=0 then gender=1 end
  s.result=s.g:fight("wild",{species=species,level=level,inside=s.member==556,
    hidden=bit.band(flags,8)~=0,gender=gender,plain=bit.band(flags,0x10)~=0,bare=bit.band(flags,4)~=0})
  assert(s.result=="caught" or s.result=="win" or s.result=="run" or s.result=="lose",
    "missing encounter result")
end

local function selectMember(s)
  local accepted,dest=s:word(),s:word()
  s:value()
  local rows={}
  local party=s.g.player.party
  for i,mon in ipairs(party) do rows[i]=s.g.battle:label(mon).."  Lv. "..mon.level end
  local index=require("src.core.game5.menu.Services").choose(s.g,"Pokémon",rows)
  if index then
    assert(party[index],"missing party member")
    s:write(dest,index-1)
  end
  s:write(accepted,index and 1 or 0)
end

-- Overlay 10 +0x6834.
local function boxes(s)
  local dest,mode=s:word(),s:value()
  local count,eggs=0,0
  for _,box in pairs(s.g.player.boxes) do
    for _,mon in pairs(box) do
      count=count+1
      if mon.egg then eggs=eggs+1 end
    end
  end
  local n=0
  if mode==0 then n=count
  elseif mode==1 or mode==2 then n=count-eggs
  elseif mode==3 then n=eggs
  elseif mode==5 then n=math.max(0,Storage.boxes*Storage.slots-count) end
  s:write(dest,n)
end

function Encounters.install(C)
  C[0x178]=encounter
  C[0x179]=function(s)
    assert(s.result and s.result~="lose","missing encounter return")
    C[0x8e](s)
  end
  C[0x17a]=function(s) C[0x8c](s) end
  C[0x17b]=function(s)
    assert(s.result,"missing encounter")
    s:write(s:word(),s.result=="lose" and 0 or 1)
  end
  C[0x17c]=function(s)
    -- Overlay 10 +19e6c maps the battle result to a script value.
    local status=({caught=0,run=1,win=2})[s.result]
    s:write(s:word(),assert(status,"missing encounter outcome"))
  end
  C[0x06]=function(s) s:value() end
  C[0x54]=function(s)
    local key,index=s:byte(),s:value()+1
    s.slots[key]=s.g.battle:label(assert(s.g.player.party[index],"missing party member"))
  end
  C[0x107]=selectMember
  C[0x121]=boxes
  C[0x40]=function(s)
    s:value()
    s:value()
    s.balance=s.g.player.money
  end
  C[0x41]=function(s) s.balance=nil end
  C[0x42]=function(s) s.balance=s.g.player.money end
  C[0xfa]=function(s)
    local p,n=s.g.player,s:value()
    assert(p.money>=n,"unaffordable price")
    p.money=p.money-n
  end
  C[0xfb]=function(s)
    local dest,n=s:word(),s:value()
    s:write(dest,s.g.player.money>=n and 1 or 0)
  end
end

return Encounters
