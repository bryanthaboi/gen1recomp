-- Gym commands use zero-based badge numbers. The save and menu are
-- one-based. Puzzle progress is written by the script only after a correct
-- switch, independently of the temporary highlight.
local Scenes=require("src.core.game5.Scenes")
local function badge(s)
  local id=s:value()
  assert(id<8,"invalid badge")
  return id+1
end
return function(C)
  -- The Castelia entry script names eight switch variables, then resets
  -- them. There are ten gate animations because two switches open pairs.
  C[0x18f]=function(s)
    assert(s.zone.id==29,"unsupported switch puzzle")
    s.switches={}
    for i=0,7 do
      local key=s:word()
      assert(key==0x4000+i,"unsupported switch variable")
      s.switches[key]=true
    end
    s.g.field.gates={}
    s:write(0x4008,0)
    s:write(0x4009,0)
  end
  C[0x06]=function(s)
    local key=s:word()
    if s.member==556 and (key==0x8031 or key==0x8032 or key==0x8010) then
      -- The castle's capacity check observes these values before its
      -- comparisons. Clearing them would select the full-storage path.
      s.lastDebugValue=s:read(key)
      return
    end
    assert(s.switches and s.switches[key],"unsupported variable reset")
    s:write(key,0)
  end
  C[0x18c]=function(s)
    local switch=s:value()
    assert(s.zone.id==29 and switch<8,"unknown Gym switch")
    s.g.field.gymSwitch=switch
  end
  C[0x18d]=function(s)
    local gate=s:value()
    assert(s.zone.id==29 and gate<10,"unknown Gym gate")
    local field=s.g.field
    field.gates=field.gates or {}
    field.gates[gate]=true
  end
  C[0x18e]=function(s)
    local trap=s:value()
    assert(s.zone.id==29 and trap<2,"unknown Gym trap")
    -- Entries 3/4 expose the corresponding hidden actor. Entries 5/6
    -- run its battle and commit the trigger only after the outcome.
    s:common(s.zone.script,3+trap)
    s:common(s.zone.script,5+trap)
  end
  C[0x1ea]=function(s)
    local id,x,height,y=s:value(),s:value(),s:value(),s:value()
    assert(s.zone.signs[id+1] and s.zone.signs[id+1].id==id,"missing sign "..id)
    local p=s.g.player
    p.services=p.services or {visited={},claimed={},care={},objects={}}
    local services=p.services
    services.signs=services.signs or {}
    services.signs[p.map]=services.signs[p.map] or {}
    services.signs[p.map][id]={x=x,y=y,height=height}
  end
  C[0x182]=function(s)
    assert(s.zone.id==18 and s:value()==1 and s:read(0x408a)==7,"unsupported Gym model")
    s.g.field.shelfOpen=true
  end
  C[0x185]=function(s)
    assert(s.zone.id==18 and s:value()==0 and s:read(0x408a)==6,"unsupported Gym animation")
    s.g.field.shelfOpen=true
  end
  C[0xd5]=function(s)
    local dest=s:word()
    s:write(dest,s.g.player.badges[badge(s)] and 1 or 0)
  end
  C[0xd6]=function(s)
    local id=badge(s)
    assert(s.result=="win" and s.badge==id,"badge without leader victory")
    s.g.player.badges[id]=true
  end
  C[0x11e]=function(s) s.badge=badge(s) end
  C[0x186]=function(s) s.g.field.curtainMask=s:value() end
  C[0x187]=function(s) s.g.field.gymSwitch=s:value() end
  C[0x188]=function(s)
    local id=s:value()
    assert(id<3,"invalid curtain")
    s.g.field.curtainMask=require("bit").bor(s.g.field.curtainMask or 0,2^id)
  end
  C[0x189]=function(s)
    assert(s.g.field.gymSwitch==s:value(),"invalid switch release")
    s.g.field.gymSwitch=nil
  end
  C[0x19f]=function(s)
    local scene=s:value()
    local presentation=({2,4,5,6,7,8,9,10})[s.badge]
    assert(s.badge and (scene==presentation or scene==s.badge+41),"unsupported presentation "..scene)
    Scenes.reveal(s.g,16,true)
    Scenes.timed(s.g,"wipe",16/60)
  end
end
