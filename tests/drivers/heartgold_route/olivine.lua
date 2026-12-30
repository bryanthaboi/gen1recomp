-- Phases: west tower ill
-- From Ecruteak to Olivine City, up the Lighthouse to Jasmine, and home with
-- the lift. Going on needs the medicine from Cianwood.
return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id and not obj.unseen then return true end end
    return false
  end
  -- Watches something that only lasts a moment.
  local function moment(name,found)
    P.observe=function()
      if found() then P.shot(name);P.observe=nil end
    end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  local function rest() walk(226,8,13,"up") end
  -- Rides the lift from the tile in front of its door.
  function P.lift(to)
    P.press("up")
    assert(p.map==446 and p.dir=="down" and var(0x4125)==1,"Inside the lift")
    P.shot("lift")
    walk(446,3,5)
    P.press("down")
    if p.map==446 then P.press("down") end
    assert(p.map==to,"The lift arrived at "..to..", not "..p.map)
  end
  local phases={}
  phases.west={needs=function()
    assert(p.map==81 and p.badges==4 and p.spawn==8,"Ecruteak Center after the Fog Badge")
  end,run=function()
    P.stock(79,4,6,"left",{drinks=8,cures={"paralyze"}})
    walk(42,340,169)
    P.shot("route38")
    P.trigger(43,278,172)
    assert(var(0x408F)==1 and p.contacts["24"],"Baoba's number")
    -- He comes out of the Gym as soon as the player passes it.
    assert(var(0x4078)==0,"The rival is still in the Gym")
    moment("rival",function() return p.map==77 and shown(3) end)
    P.trigger(77,272,241)
    seen("the rival")
    assert(var(0x4078)==1 and not shown(3),"The rival left")
    P.shot("city")
    walk(138,6,26)
    assert(not shown(0) and not shown(1) and not shown(2),"Nobody but the guide in the Gym")
    P.shot("gym")
    rest()
  end,after=function()
    assert(p.map==226 and p.spawn==7 and p.hp==p.maxHp,"Olivine Center")
    assert(var(0x4078)==1 and var(0x408F)==1,"After the rival and Baoba")
  end}
  phases.tower={needs=phases.west.after,run=function()
    P.stock(227,4,6,"left",{drinks=8,cures={"paralyze"}})
    walk(115,8,15)
    P.shot("lighthouse")
    walk(223,15,9)
    P.shot("fourth")
    moment("fall",function() return p.map==221 and p.jump and p.jump>20 end)
    P.press("right")
    assert(P.at(221,15,3) and p.dir=="down" and not p.hidden and var(0x40A7)==0,"Fell outside")
    seen("the fall")
    P.shot("outside")
  end,after=function() assert(P.at(221,15,3),"Outside on the third floor") end}
  phases.ill={needs=phases.tower.after,run=function()
    walk(225,9,9)
    P.shot("room")
    walk(225,7,9,"up")
    assert(var(0x40A5)==1 and flag(472) and not shown(0),"Jasmine opened the door")
    P.shot("open")
    walk(225,8,5)
    P.lift(115)
    rest()
  end,after=function()
    assert(p.map==226 and var(0x40A5)==1 and p.hp==p.maxHp,"Looking for medicine")
  end}
  return phases
end
