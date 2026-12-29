-- Day Care counter, the egg handover and hatching.
-- Overlay 10 command table 0x0217062c.
local Breeding=require("src.core.game5.Breeding")
local DSHooks=require("src.mods.DSHooks")
local DayCare={}

local function care(s) return require("src.core.game5.Services").care(s.g.player) end
local function entry(s) return assert(care(s).care[s:value()+1],"missing Day Care Pokémon") end
local function gained(e) return e.mon.level-e.level end

function DayCare.install(C)
  C[0x24d]=function(s)
    local id=s:value()
    s:value() -- form
    s.g.audio:cry(id)
  end
  C[0x5b]=function(s)
    local key,e=s:byte(),entry(s)
    s.slots[key]=s.g.battle:label(e.mon)
  end
  C[0xeb]=function(s) s:write(s:word(),care(s).eggWaiting and 1 or 0) end
  C[0xec]=function(s)
    local state,p=care(s),s.g.player
    assert(state.eggWaiting and #state.care==2 and #p.party<6,"no egg to receive")
    local data,one,two=s.g.battle.data,state.care[1].mon,state.care[2].mon
    local egg,mother,father=Breeding.create(data,one,two,p)
    p.party[#p.party+1]=egg
    state.eggWaiting=nil
    s:write(0x4139,0)
    DSHooks.eggCreated(p,egg,mother,father,(select(2,Breeding.compatibility(data,p,one,two))))
  end
  C[0xed]=function(s)
    care(s).eggWaiting=nil
    s:write(0x4139,0)
  end
  C[0xee]=function(s) s:write(s:word(),#care(s).care) end
  C[0xef]=function(s)
    local list=care(s).care
    s:write(s:word(),#list<2 and 0
      or Breeding.compatibility(s.g.battle.data,s.g.player,list[1].mon,list[2].mon))
  end
  C[0xf0]=function(s)
    assert(require("src.core.game5.Services").deposit(s.g,s:value()+1),"can't leave that Pokémon")
  end
  C[0xf1]=function(s)
    assert(require("src.core.game5.Services").withdraw(s.g,s:value()+1),"can't take that Pokémon")
  end
  local function read(op,fn)
    C[op]=function(s)
      local dest=s:word()
      s:write(dest,fn(entry(s)))
    end
  end
  read(0xf2,function(e) return e.mon.id end)
  read(0xf3,function(e) return e.mon.form or 0 end)
  read(0xf4,function(e) return e.mon.level end)
  read(0xf5,gained)
  read(0xf6,function(e) return 100*(1+gained(e)) end)
  read(0xf8,function(e) return e.mon.gender or 2 end)
  C[0xf7]=function(s)
    local dest,rows=s:word(),{}
    for i,mon in ipairs(s.g.player.party) do
      rows[i]=s.g.battle:label(mon)..(mon.egg and "" or "  Lv. "..mon.level)
    end
    local index=require("src.core.game5.menu.Services").choose(s.g,"Pokémon",rows)
    s:write(dest,index and index-1 or 255)
  end
  C[0x251]=function(s)
    local dest,kind,mon=s:word(),s:value(),entry(s).mon
    assert(kind==0,"unsupported Day Care detail")
    -- +0x5da38: an unnamed Nidoran already shows its symbol.
    local plain=(mon.id==29 or mon.id==32) and not mon.nickname
    s:write(dest,(plain or mon.gender==nil) and 0 or mon.gender+1)
  end
  C[0x106]=function(s)
    local dest,g=s:word(),s.g
    local index=assert(Breeding.ready(g.player),"no egg is ready")
    s:write(dest,index-1)
    local mon=g.player.party[index]
    local egg={}
    for key,value in pairs(mon) do egg[key]=value end
    local Scenes=require("src.core.game5.Scenes")
    Scenes.cover(g,"field",12)
    Breeding.hatch(g.battle.data,g.player,mon,g)
    Scenes.reveal(g,12)
    g.audio:cry(mon.id)
    local name=g.battle:name(mon.id,mon.form)
    local function line(id) return (g.text:get(260,id,true):gsub("{0101:0}",name):gsub("{.-}","")) end
    g:say(line(1))
    if g:ask(line(2)) then mon.nickname=require("src.core.game5.Story").nickname(g,mon) end
    DSHooks.hatched(g,mon,egg,mon.id)
  end
  C[0x10f]=function(s)
    local dest,id,form=s:word(),s:value(),s:value()
    local p,data=s.g.player,s.g.battle.data
    if #p.party>=6 then return s:write(dest,0) end
    local given=DSHooks.gift(s.g,{species=id,level=1,isEgg=true}).species
    if given~=id then form=0 end
    local egg=Breeding.laid(p,Breeding.wrap(data,data:mon(given,1,nil,form~=0 and form or nil)),60003)
    p.party[#p.party+1]=egg
    s:write(dest,1)
    DSHooks.eggCreated(p,egg)
  end
end

return DayCare
