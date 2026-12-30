-- Phases: traps petrel ariana electrodes
-- The Rocket hideout under the shop in Mahogany Town: statues, floor traps, the
-- passwords, Ariana beside Lance, the three Electrodes and HM05. Starts in
-- Mahogany after Lance has flown ahead from the Lake of Rage, and ends in
-- Mahogany's Center.
local Inventory=require("src.core.game4.Inventory")
local SHOP,B1,B2,B3,CENTER=116,247,248,249,246
local HM05=424
local statues={{44,4},{18,4},{44,11},{44,29},{18,29}}
-- One trap of each kind, and the levels they are on.
local traps={{12,17,"koffing"},{13,16,"voltorb"},{15,16,"geodude"}}

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id and not obj.unseen then return true end end
    return false
  end
  local function rest() walk(CENTER,8,13,"up") end
  -- Watches something that only lasts a moment.
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  -- Walks onto a tile that starts a scene.
  local function scene(map,x,z,id,value,what)
    P.trigger(map,x,z)
    assert(var(id)==value,what)
  end
  local phases={}
  phases.traps={needs=function()
    assert(var(0x40A8)==1 and not flag(504),"Lance is in the shop")
  end,run=function()
    P.trigger(SHOP,5,8)
    assert(var(0x40A8)==2 and flag(504),"The stairs are open")
    P.shot("shop")
    -- The first two statues can't be avoided. The others are, on the way.
    for i=1,2 do
      moment("alarm"..i,function() return (game.alarm or 0)>=0.5 end)
      local fights=#P.log
      scene(B1,statues[i][1],statues[i][2],0x40AC+i,2,"Statue "..i)
      seen("the alarm")
      assert(P.log[fights+1]==223 and P.log[fights+2]==224,"Two Rockets come")
    end
    for _,trap in ipairs(traps) do
      moment(trap[3],function() return game.world.effect and game.world.effect.tick>=10 end)
      P.trigger(B1,trap[1],trap[2])
      seen("the trap")
      assert(P.log[#P.log]=="wild","A trap has a Pokémon in it")
    end
    walk(B1,10,29)
    P.trigger(B2,11,28)
    assert(var(0x40A9)==1 and flag(485),"Lance heals the party")
    P.shot("lance")
  end,after=function()
    assert(p.map==B2 and var(0x40A9)==1 and p.hp==p.maxHp,"Healed on B2F")
    assert(var(0x40B2)==1 and var(0x40B3)==1 and var(0x40B4)==1,"Three traps are gone")
  end}
  phases.petrel={needs=phases.traps.after,run=function()
    P.beat(B2,220);P.beat(B2,218)
    walk(B2,31,23,"up")
    assert(var(0x40A9)==1 and not flag(0xD3),"The door asks for a password")
    P.trigger(B3,50,29)
    assert(var(0x40AC)==1 and flag(486),"Lance goes ahead")
    P.beat(B3,222);P.beat(B3,404)
    assert(p.trainers["222"] and p.trainers["404"],"Both passwords")
    walk(B2,50,28)
    scene(B3,20,18,0x40AC,3,"The rival")
    P.shot("rival")
    walk(B3,23,16,"up")
    P.shot("door")
    scene(B3,23,12,0x40AC,4,"Petrel")
    assert(P.log[#P.log]==488 and flag(500) and flag(586),"Murkrow knows the last password")
    P.shot("office")
    -- The entry script turns an open door north on Continue, so save elsewhere.
    scene(B2,11,4,0x40AC,5,"Murkrow on B2F")
  end,after=function() assert(p.map==B2 and var(0x40AC)==5,"Following Murkrow") end}
  phases.ariana={needs=phases.petrel.after,run=function()
    scene(B3,50,4,0x40AC,6,"Murkrow on B3F")
    scene(B2,50,29,0x40AC,7,"Murkrow at the end of the way")
    scene(B2,30,27,0x40AC,8,"The door")
    assert(var(0x40A9)==3 and flag(0xD3),"Murkrow opened it")
    P.shot("open")
    scene(B2,30,19,0x40AC,9,"Ariana")
    assert(var(0x40A9)==4 and flag(0x998) and shown(0),"Lance takes the right side")
    P.shot("won")
    walk(B3,50,28)
  end,after=function() assert(p.map==B3 and var(0x40AC)==9,"Three Electrodes are left") end}
  phases.electrodes={needs=phases.ariana.after,run=function()
    walk(B2,50,28) -- the door only opens once the player is on this floor
    for i=1,3 do
      if i==2 then P.shot("generators") end
      walk(B2,20,10+2*i,"right")
      assert(P.log[#P.log]=="wild" and flag(0xCA+i) and flag(0x96A+i),"Electrode "..i)
    end
    assert(flag(0xCA) and var(0x40AC)==10 and Inventory.count(p,HM05)==1,"HM05 from Lance")
    P.shot("quiet")
    rest()
  end,after=function()
    assert(p.map==CENTER and p.hp==p.maxHp and flag(0xCA) and Inventory.count(p,HM05)==1,"Rested in Mahogany")
    assert(var(0x410F)==1 and flag(506) and not flag(507),"No more toll on Route 43")
  end}
  return phases
end
