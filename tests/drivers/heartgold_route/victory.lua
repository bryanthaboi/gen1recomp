-- Phases: boulders plateau
-- Victory Road from the gate to Indigo Plateau: the boulder on the first
-- floor, three falls through holes, a boulder and TM26 between them, then the
-- rival.
-- Starts anywhere the walker can reach the gate from, with all eight Badges
-- and HM04. Ends at the nurse of the Pokémon League.
local Inventory=require("src.core.game4.Inventory")
local solve=require("tests.drivers.heartgold_route.boulders")
local GATE,ONE,TWO,THREE,PLATEAU,LOBBY=299,124,178,179,58,300
local HM04,TM26,STRENGTH,MET=423,353,"2402",0x40C5
-- What Earthquake replaces: a move that leaves its user confused.
local wild={[152]=80,[158]=37}
local rivals={[152]=268,[155]=272,[158]=264}

return function(game,P)
  local p,walk=P.player,P.walk
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function rock(map,id)
    local o=game.world:object(map,id)
    return o.x..","..o.z
  end
  -- Walks and pushes to a place on this floor. The way is looked up again
  -- before every key, as a push doesn't come with the press that only turns.
  local function cross(x,z)
    local map,pushes=p.map,0
    for _=1,400 do
      if P.at(map,x,z) then return pushes end
      local way=assert(solve(game.world,p,function(a,b) return a==x and b==z end),"No way to "..x..","..z)
      local step=way[1]
      if step.push and not p.flags[STRENGTH] then P.talk(step.dir) end
      local before=step.push and rock(map,step.push)
      P.press(step.dir)
      assert(p.map==map,"Left the floor")
      if step.push and rock(map,step.push)~=before then
        pushes=pushes+1
        print("boulder",step.push,before,rock(map,step.push))
      end
    end
    error("Lost on map "..map)
  end
  -- What the lead shouldn't give up for something stronger: Body Slam, Surf,
  -- Earthquake, Crunch and Magical Leaf last and find little to resist them.
  P.keep={[34]=true,[57]=true,[89]=true,[242]=true,[345]=true}
  local phases={}
  phases.boulders={needs=function()
    assert(p.badges>=8 and var(0x4110)>0,"The guard lets the player through")
    assert(var(MET)==0,"The rival is yet to come")
  end,run=function()
    P.equip(HM04)
    walk(ONE,46,58)
    P.shot("first")
    assert(not P.reachable(ONE,19,8),"The corridor is shut")
    assert(cross(19,8)==1,"One push")
    P.shot("up")
    walk(TWO,7,30)
    assert(not p.flags[STRENGTH],"Strength ends at the stairs")
    P.shot("second")
    walk(THREE,49,38)
    P.shot("third")
    P.trigger(THREE,55,42)
    assert(P.at(TWO,57,42) and not p.hidden,"Down the first hole")
    P.shot("below")
    assert(cross(55,22)==2,"Two pushes")
  end,after=function()
    assert(P.at(TWO,55,22) and rock(TWO,4)~="50,28" and p.flags[STRENGTH],"Before the third stair")
  end}
  phases.plateau={needs=phases.boulders.after,run=function()
    walk(THREE,54,21)
    P.trigger(THREE,26,38)
    assert(P.at(TWO,28,38),"Down the second hole")
    walk(THREE,25,44)
    -- One more hole leads to the west of the second floor, where Earthquake
    -- lies, for the battles ahead.
    P.trigger(THREE,20,18)
    for _,o in ipairs(game.world:allObjects(TWO)) do if o.item==TM26 then P.meet(TWO,o.id) end end
    assert(Inventory.count(p,TM26)==1,"TM26")
    P.teach(TM26,1,wild[p.starter])
    -- He comes from behind once the player is past the last corner.
    P.trigger(THREE,38,21)
    local id=rivals[p.starter]
    assert(P.log[#P.log]==id and var(MET)==1,"The rival with team "..id)
    P.shot("rival")
    walk(PLATEAU,912,217)
    P.shot("indigo")
    walk(LOBBY,6,21,"up")
    P.shot("lobby")
  end,after=function()
    assert(P.at(LOBBY,6,21) and p.hp==p.maxHp and p.spawn==22,"Rested in the Pokémon League")
  end}
  return phases
end
