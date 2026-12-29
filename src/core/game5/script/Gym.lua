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
    assert(s.badge and (scene==s.badge+1 or scene==s.badge+41),"unsupported presentation "..scene)
    Scenes.reveal(s.g,16,true)
    Scenes.timed(s.g,"wipe",16/60)
  end
end
