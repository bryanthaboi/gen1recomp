-- Phases: cave mewtwo
-- Cerulean Cave after the last Badge, when nobody guards the door any more:
-- all three floors with what Rock Smash and Rock Climb open, and Mewtwo. A
-- lost battle is tried again. Starts anywhere the walker can reach Cerulean's
-- Center from and ends there.
local Inventory=require("src.core.game4.Inventory")
local CENTER,CITY,DOOR,UPSTAIRS,DEPTHS=428,52,145,450,451
local MASTER_BALL,TM24,HM06,MEWTWO=1,351,425,150

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function shown(id)
    for _,o in ipairs(game.world:objects(p.map)) do if o.id==id then return true end end
    return false
  end
  local function take(id,map,x,z,dir)
    local before=Inventory.count(p,id)
    walk(map,x,z,dir)
    assert(Inventory.count(p,id)==before+1,("Item %d from %d/%d/%d"):format(id,map,x,z))
  end
  local phases={}
  phases.cave={needs=function()
    assert(flag(783),"The guard of the cave has left")
    assert(not flag(773) and not flag(0x16B),"Mewtwo is there")
    assert(P.knower(57) and Inventory.count(p,HM06)==1,"Somebody surfs, and Rock Smash")
  end,run=function()
    walk(CENTER,8,13,"up")
    P.equip(HM06)
    walk(CITY,1290,109)
    P.shot("door")
    walk(DOOR,49,41)
    P.shot("first")
    walk(UPSTAIRS,40,33)
    P.shot("second")
    take(TM24,UPSTAIRS,56,18,"up")
    P.shot("rocks")
  end,after=function()
    assert(p.map==UPSTAIRS and flag(1264) and not flag(773),"With the TM of the second floor")
  end}
  phases.mewtwo={needs=phases.cave.after,run=function()
    for try=1,4 do
      walk(DEPTHS,56,25)
      assert(shown(14),"Mewtwo")
      P.shot("mewtwo")
      local n=#P.log
      P.losing,P.catching=true,Inventory.count(p,MASTER_BALL)>0
      P.talk("up")
      P.losing,P.catching=nil,nil
      assert(#P.log==n+1 and P.log[#P.log]=="wild" and P.pictured.foe.species==MEWTWO and P.pictured.foe.level==70,
        "Mewtwo at level 70")
      if not P.lost then break end
      print("lost to Mewtwo",try)
      assert(try<4 and p.map~=DEPTHS and not flag(773),"It waits in its cave")
      walk(CENTER,8,13,"up")
    end
    P.shot("alone")
    assert(not shown(14),"Mewtwo has gone")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(P.at(CENTER,8,13) and p.hp==p.maxHp,"Back in Cerulean City")
    assert(flag(773),"Mewtwo was met")
  end}
  return phases
end
