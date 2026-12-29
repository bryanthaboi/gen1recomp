-- Phases: dance hooh eastward
-- SoulSilver: tidalbell lugia eastward
-- From Ecruteak's Center up the Bell Tower: the Kimono Girls' dance, Ho-Oh in
-- the Master Ball (a lost battle is tried again), then on foot to New Bark
-- Town, where nobody holds the player back in the east any more.
local Inventory=require("src.core.game4.Inventory")
local TOWN,CENTER,STATION,TOP,ROOF=60,81,83,341,340
local MASTER_BALL,CLEAR_BELL,HOOH=1,474,250

return function(game,P)
  local p,walk=P.player,P.walk
  local silver=game.version=="soulsilver"
  local level=silver and 70 or 45
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id then return true end end
    return false
  end
  -- The monk of the Barrier Station is back in the way on every visit.
  local function climb()
    walk(STATION,15,8,"up")
    walk(ROOF,15,21)
  end
  local function owned()
    local n=0
    local function count(mon) if mon.species==HOOH then n=n+1;assert(mon.level==level,"Ho-Oh at level "..level) end end
    for _,mon in ipairs(p.party) do count(mon) end
    for _,mon in ipairs(p.box) do count(mon) end
    return n
  end
  local phases={}
  phases.dance={needs=function()
    assert(Inventory.count(p,CLEAR_BELL)==1 and flag(0x103),"With the Clear Bell")
    assert(var(0x40F3)==1 and var(0x40FA)==1 and not flag(580) and not flag(0x10A),"The Kimono Girls wait on the roof")
  end,run=function()
    climb()
    assert(shown(0) and shown(4) and not shown(5),"Five Kimono Girls, no Ho-Oh")
    P.shot("roof")
    local pictures={bell=function(l) return l.bell and #l.bell:models()==1 end,
      corners=function(l) return l.bell and #l.bell:models()==5 end}
    local film
    P.observe=function()
      local legend=game.world.legend
      for name,found in pairs(pictures) do
        if legend and found(legend) then pictures[name]=nil;P.shot(name) end
      end
      if game.pc and game.pc.film then film=true end
    end
    P.trigger(ROOF,15,20)
    P.observe=nil
    assert(not next(pictures),"The Clear Bell and the bells of the corners")
    assert(film,"Ho-Oh's flight")
    assert(p.map==ROOF and shown(0) and shown(4) and shown(5) and not game.world.legend,"Ho-Oh among them")
    P.shot("hooh")
    -- It is still there when the player comes back. A save up here would let
    -- a Kimono Girl turn round, as the cartridge does on every return.
    walk(TOP,12,17)
  end,after=function()
    assert(p.map==TOP and flag(0x10A) and var(0x40FA)==2 and not flag(0x108) and not flag(578),"Ho-Oh has come")
  end}
  phases.hooh={needs=function()
    if silver then
      assert(flag(0x105) and not flag(0x108) and not flag(578),"Ho-Oh awaits on the roof")
    else phases.dance.after() end
  end,run=function()
    -- The way past the Kimono Girls is only known up there.
    if silver then climb() else walk(ROOF,15,21) end
    assert(shown(0)~=silver and shown(4)~=silver and shown(5),"Ho-Oh on the roof")
    for try=1,4 do
      local n=#P.log
      P.losing,P.catching=true,Inventory.count(p,MASTER_BALL)>0
      if silver then
        -- The Master Ball went to Lugia. Keep Ho-Oh for the Ruins of Alph.
        for id=2,16 do
          if Inventory.count(p,id)>0 then P.catching=true;P.ball=id;break end
        end
      end
      walk(ROOF,15,17,"up")
      P.losing,P.catching,P.ball=nil,nil,nil
      assert(#P.log==n+1 and P.log[#P.log]=="wild" and P.pictured.foe.species==HOOH and P.pictured.foe.level==level,
        "Ho-Oh at level "..level)
      if not P.lost then break end
      print("lost to Ho-Oh",try)
      assert(try<4 and p.map~=ROOF and not flag(0x108) and not flag(578),"It waits on the roof")
      climb()
    end
    P.shot("met")
    assert(not shown(5),"Ho-Oh has gone")
    -- The monk steps aside for good now, which shows once inside.
    walk(STATION,15,6)
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(flag(0x108) and var(0x4081)==3 and flag(580) and flag(578),"Met Ho-Oh")
    assert(not flag(0x116) or owned()==1 and p.caught[tostring(HOOH)],"Caught Ho-Oh")
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Ecruteak City")
  end}
  phases.eastward={needs=function()
    if game.version=="soulsilver" then
      assert(flag(0x109) and var(0x4081)==3,"Met Lugia")
    else phases.hooh.after() end
  end,run=function()
    -- Two or three tiles more than Mom or the friend would let anybody go.
    walk(TOWN,699,400)
    walk(TOWN,703,400)
    P.shot("east")
  end,after=function()
    assert(P.at(TOWN,703,400) and var(0x4081)==3,"In the water before Route 27")
  end}
  return phases
end
