-- Phases: islands lugia
-- With the Silver Wing from Pewter City: over the water from Cianwood into the
-- northeastern Whirl Island, down to the monk, and to Lugia in the Master Ball
-- if there is one left. A lost battle is tried again. Starts anywhere the
-- walker can reach Cianwood's Center from and ends there.
local Inventory=require("src.core.game4.Inventory")
local CIANWOOD,SEA,TOP,FIRST,SECOND,THIRD,BASIN=236,95,121,242,243,486,244
local MASTER_BALL,LUGIA=1,249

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
  local function owned()
    for _,list in ipairs({p.party,p.box}) do
      for _,mon in ipairs(list) do if mon.species==LUGIA then assert(mon.level==70,"Lugia at level 70");return true end end
    end
  end
  local phases={}
  phases.islands={needs=function()
    assert(flag(0x94) and not flag(579),"With the Silver Wing")
    assert(not flag(0x106) and not flag(0x117),"The monk still stands in the way")
    assert(P.knower(57) and P.knower(250),"Somebody surfs and somebody crosses whirlpools")
  end,run=function()
    walk(CIANWOOD,8,13,"up")
    walk(SEA,237,342)
    P.shot("island")
    walk(TOP,37,24)
    P.shot("cave")
    take(2,TOP,48,22,"up")
    walk(FIRST,42,48)
    P.shot("first")
    walk(SECOND,36,29)
    P.shot("monk")
    local wing
    P.observe=function()
      if not wing and game.world.legend then wing=true;P.shot("wing") end
    end
    P.talk("down")
    P.observe=nil
    assert(wing and flag(0x106),"The monk has seen the Silver Wing")
    P.shot("aside")
    walk(THIRD,16,28)
    P.shot("third")
  end,after=function()
    assert(p.map==THIRD and flag(0x106) and not flag(0x109),"Before Lugia's cave")
  end}
  phases.lugia={needs=phases.islands.after,run=function()
    for try=1,4 do
      walk(BASIN,16,33)
      assert(shown(5) and not game.follower,"Lugia, and the player alone")
      P.shot("basin")
      walk(BASIN,16,18)
      P.shot("lugia")
      local n=#P.log
      P.losing,P.catching=true,Inventory.count(p,MASTER_BALL)>0
      P.talk("up")
      P.losing,P.catching=nil,nil
      assert(#P.log==n+1 and P.log[#P.log]=="wild" and P.pictured.foe.species==LUGIA and P.pictured.foe.level==70,
        "Lugia at level 70")
      if not P.lost then break end
      print("lost to Lugia",try)
      assert(try<4 and p.map~=BASIN and not flag(0x109) and not flag(579),"It waits in its cave")
      walk(CIANWOOD,8,13,"up")
      walk(SECOND,34,30)
    end
    P.shot("alone")
    assert(not shown(5) and not shown(8),"Lugia has gone, and the whirl with it")
    assert(flag(0x117)==(owned()==true),"Caught or not")
    -- The monk steps aside once the player is on his floor.
    walk(SECOND,31,32)
    walk(SECOND,34,30,"up")
    P.shot("news")
    walk(CIANWOOD,8,13,"up")
  end,after=function()
    assert(P.at(CIANWOOD,8,13) and p.hp==p.maxHp,"Back in Cianwood")
    assert(flag(0x109) and flag(579),"Lugia was met")
  end}
  return phases
end
