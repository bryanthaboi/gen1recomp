-- Phases: basementdoor switches cardkey
-- The takeover underground: Petrel's Basement Key opens the door on B1F, the
-- three switches of B2F the way to the warehouse, and the Director there hands
-- over the Card Key. Starts anywhere the walker can reach Goldenrod City from.
-- Ends in Goldenrod's Center, through the basement of the Department Store.
local Inventory=require("src.core.game4.Inventory")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART,HALL,SHOPS,GATES,WAREHOUSE,STORE,LIFT,FLOOR=185,79,118,199,201,202,200,441,191
local BASEMENT_KEY,CARD_KEY=476,475
local rivals={[152]=289,[155]=271,[158]=288}

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id and not obj.unseen then return true end end
    return false
  end
  local function takeover() return var(0x4077)==4 end
  -- One man walks up and down between two containers, and the one he looks at
  -- is moved. He is spoken to from the side, or he couldn't walk on.
  local function beside(z,dir,done)
    local man=game.world:object(STORE,4)
    for _=1,6000 do
      if flag(done) then return end
      if not P.at(STORE,6,z) then walk(STORE,6,z)
      elseif man.z~=z or man.dir~=dir then P.tick()
      else P.tap(p.dir=="left" and "z" or "left");P.settle() end
    end
  end
  local phases={}
  phases.basementdoor={needs=function()
    assert(takeover() and Inventory.count(p,BASEMENT_KEY)==1 and not flag(448),"After Petrel")
    assert(var(0x40E7)==2 and not flag(567),"A Kimono Girl is in the tunnel")
  end,run=function()
    if Fighter.supply(p)<8 then P.stock(MART,4,6,"left",{drinks=9,cures={"poison"},revive=true}) end
    walk(CENTER,8,13,"up")
    P.trigger(SHOPS,16,31)
    P.shot("kimono")
    assert(var(0x40E7)==3 and flag(567) and not shown(12),"She goes on her way")
    walk(SHOPS,25,31)
    P.shot("locked")
    P.talk("up")
    P.shot("unlocked")
    walk(HALL,25,8)
  end,after=function()
    assert(P.at(HALL,25,8) and flag(448) and takeover(),"Behind the locked door")
    assert(Inventory.count(p,BASEMENT_KEY)==1 and not flag(0x9B),"Above the gates")
  end}
  phases.switches={needs=phases.basementdoor.after,run=function()
    P.trigger(GATES,19,5)
    assert(P.log[#P.log]==rivals[p.starter] and var(0x40A0)==1 and not shown(28),"The rival")
    walk(CENTER,8,13,"up")
    -- Red, green and blue together open the way to the last room.
    for i,name in ipairs({"red","green","blue"}) do
      assert(not P.reachable(GATES,23,15),"The gates before "..name)
      walk(GATES,11-i,9,"up")
      P.shot(name)
    end
    assert(P.reachable(GATES,23,15),"The way to the last room")
    walk(GATES,23,15)
    P.shot("before")
    P.talk("up")
    P.shot("purple")
    assert(flag(0x9B) and P.reachable(GATES,20,5),"The short way out")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(P.at(CENTER,8,13) and p.hp==p.maxHp and flag(0x9B) and var(0x40A0)==1,"The purple gate stays open")
  end}
  phases.cardkey={needs=phases.switches.after,run=function()
    -- Only the floor's own script knows that the purple gate is open.
    walk(GATES,20,5)
    walk(WAREHOUSE,4,17)
    P.shot("warehouse")
    walk(WAREHOUSE,20,14)
    P.shot("director")
    P.talk("up")
    assert(Inventory.count(p,CARD_KEY)==1 and flag(449),"The Card Key")
    walk(STORE,25,4)
    P.shot("basement")
    walk(STORE,17,15,"up")
    assert(flag(0x96),"The first container")
    P.shot("container")
    beside(15,"up",0x97)
    beside(16,"down",0x98)
    assert(flag(0x97) and flag(0x98),"All three containers")
    P.shot("moved")
    walk(STORE,18,7)
    P.press("up")
    assert(p.map==LIFT,"Inside the lift")
    P.shot("lift")
    P.choose=function(list)
      for i,item in ipairs(list.items) do if item.text=="1F" then return list.cursor==i and "z" or P.toRow(list,i) end end
    end
    walk(LIFT,2,6,"left")
    P.choose=nil
    walk(FLOOR,19,3)
    P.shot("store")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(P.at(CENTER,8,13) and p.spawn==6 and p.hp==p.maxHp,"Rested in Goldenrod")
    assert(takeover() and Inventory.count(p,CARD_KEY)==1 and flag(449) and flag(0x9B),"The Card Key")
    for _,id in ipairs({0x96,0x97,0x98}) do assert(flag(id),"Container "..id.." stays moved") end
  end}
  return phases
end
