-- Phases: islands lugia
-- SoulSilver: belltower hooh
-- With the Silver Wing, over the water from Cianwood into the
-- northeastern Whirl Island, down to the monk, and to Lugia in the Master Ball
-- if there is one left. A lost battle is tried again. Starts anywhere the
-- walker can reach Cianwood's Center from and ends there.
local Inventory=require("src.core.game4.Inventory")
local CIANWOOD,SEA,TOP,FIRST,SECOND,THIRD,BASIN=236,95,121,242,243,486,244
local MASTER_BALL,LUGIA=1,249

return function(game,P)
  local p,walk=P.player,P.walk
  local silver=game.version=="soulsilver"
  local level=silver and 45 or 70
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
      for _,mon in ipairs(list) do if mon.species==LUGIA then assert(mon.level==level,"Lugia at level "..level);return true end end
    end
  end
  local phases={}
  phases.islands={needs=function()
    assert(flag(0x94) and flag(579)==silver,"Silver Wing and correct pre-ceremony state")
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
  phases.tidalbell={needs=function()
    phases.islands.after()
    assert(silver and flag(0x104) and Inventory.count(p,503)==1,"With the Tidal Bell")
    assert(p.vars[tostring(0x40FA)]==1 and flag(579),"The Kimono Girls are waiting")
  end,run=function()
    local bells,film
    P.observe=function()
      local dance=game.world.legend
      if not bells and dance and dance.bell and #dance.bell:models()==3 then
        bells=true
        P.shot("tidalbell")
      end
      if game.pc and game.pc.film then film=true end
    end
    P.trigger(BASIN,16,36)
    P.observe=nil
    assert(bells and film,"The three bells and Lugia's arrival")
    assert(p.map==BASIN and shown(5) and not game.world.legend,"Lugia among the Kimono Girls")
    walk(THIRD,16,28)
  end,after=function()
    phases.islands.after()
    assert(p.vars[tostring(0x40FA)]==2 and not flag(579),"Lugia has arrived")
  end}
  phases.lugia={needs=silver and phases.tidalbell.after or phases.islands.after,run=function()
    for try=1,4 do
      walk(BASIN,16,37) -- enter before routing around the Kimono Girls
      walk(BASIN,16,33)
      assert(shown(5) and not game.follower,"Lugia, and the player alone")
      P.shot("basin")
      walk(BASIN,16,18)
      P.shot("lugia")
      local n=#P.log
      P.losing,P.catching=true,Inventory.count(p,MASTER_BALL)>0
      P.talk("up")
      P.losing,P.catching=nil,nil
      assert(#P.log==n+1 and P.log[#P.log]=="wild" and P.pictured.foe.species==LUGIA and P.pictured.foe.level==level,
        "Lugia at level "..level)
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
