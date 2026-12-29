-- Trade partners, the save a common event asks for and other small checks.
local Records={}

-- Overlay 21 +0x47bdc: the trainer card holds how many people traded.
function Records.traded(p,name)
  local services=require("src.core.game5.Services").care(p)
  services.partners=services.partners or {}
  local list=services.partners
  for _,known in ipairs(list) do if known==name then return end end
  if #list<999 then list[#list+1]=name end
end

function Records.valid(list)
  if list==nil then return true end
  if type(list)~="table" or #list>999 then return false end
  local n=0
  for key,name in pairs(list) do
    if type(key)~="number" or type(name)~="string" or #name>64 then return false end
    n=n+1
  end
  return n==#list
end

function Records.answers(list)
  if list==nil then return true end
  if type(list)~="table" then return false end
  for key,n in pairs(list) do
    local question=type(key)=="string" and key:match("^%d+$") and tonumber(key)
    if not question or question>=30 or type(n)~="number" or n%1~=0 or n<0 or n>=64 then return false end
  end
  return true
end

function Records.install(C)
  C[0x239]=function(s)
    s:write(s:word(),#(require("src.core.game5.Services").care(s.g.player).partners or {}))
  end
  C[0x5a]=function(s)
    local key,id=s:byte(),s:value()
    s.slots[key]=require("src.core.game5.script.Phrases").word(s.g.text,id)
  end
  C[0x24c]=function(s)
    s:write(s:word(),require("src.core.game5.script.Rewards").onFoot(s.g.player) and 1 or 0)
  end
  -- Overlay 10 +0x17bb0. Question 8 is the first partner Pokémon.
  C[0x21c]=function(s)
    local question,answer=s:value(),s:value()
    assert(question<30 and answer<64,"invalid survey answer")
    local services=require("src.core.game5.Services").care(s.g.player)
    services.answers=services.answers or {}
    services.answers[tostring(question)]=answer
  end
  C[0x101]=function(s)
    local dest,mon=s:word(),s.g.player.party[s:value()+1]
    s:write(dest,mon and (mon.egg or mon.hp==mon.maxHp) and 1 or 0)
  end
  C[0x17d]=function(s) s.result=s.g:fight("tutorial") end
  C[0x153]=function(s) s:write(s:word(),require("src.core.game5.Story").pickStarter(s.g)-1) end
  -- Common event 2003. One save slot, always written whole.
  C[0x138]=function(s)
    s:write(s:word(),0)
    s:write(s:word(),0)
    s:write(s:word(),1)
  end
  C[0x137]=function(s)
    local dest=s:word()
    s:write(dest,require("src.core.game5.Lifecycle").write(s.g) and 1 or 0)
  end
  C[0x19c]=function(s) s:value() end
  C[0x19d]=function() end
  -- Script member 885 hands over Dream World items, which never arrive.
  C[0x1ef]=function(s)
    local mode,dest=s:value(),s:word()
    assert(mode==0 or mode==4,"no Dream World items")
    s:write(dest,0)
  end
end

return Records
