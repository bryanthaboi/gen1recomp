-- Phases: toll gyarados lance
-- North from Mahogany Town: the Rockets' toll, the red Gyarados, and Lance, who
-- flies ahead to the shop and finds the stairs. Ends in Mahogany's Center.
local Inventory=require("src.core.game4.Inventory")
local TOWN,SHOP,CENTER,ROUTE,GATE,LAKE=87,116,246,45,245,88
local SCALE=478

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id and not obj.unseen then return true end end
    return false
  end
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  local phases={}
  phases.toll={needs=function()
    assert(p.map==CENTER and var(0x40A8)==0 and not flag(0xCA),"Before the Lake of Rage")
  end,run=function()
    walk(ROUTE,536,146)
    local money=p.money
    walk(GATE,5,3)
    assert(p.money==math.max(0,money-1000) and var(0x410F)==1,"Paid the toll")
    P.shot("gate")
    walk(ROUTE,536,130)
  end,after=function()
    assert(p.map==ROUTE and p.z==130 and shown(0),"North of the gate")
  end}
  phases.gyarados={needs=phases.toll.after,run=function()
    walk(LAKE,528,84)
    P.shot("rain")
    assert(game.world:weather(LAKE)==1 and shown(3) and not shown(8),"Rain and a red Gyarados")
    -- It swims about.
    moment("gyarados",function() return p.travel=="surf" and math.abs(p.x-525)+math.abs(p.z-71)<=5 end)
    P.meet(LAKE,3)
    seen("the red Gyarados")
    P.shot("after")
  end,after=function()
    assert(p.map==LAKE and flag(483) and not flag(484) and not shown(3) and shown(8),"Lance has come")
    assert(Inventory.count(p,SCALE)==1 and flag(0xC9),"The Red Scale")
  end}
  phases.lance={needs=phases.gyarados.after,run=function()
    walk(LAKE,528,84)
    P.shot("lance")
    local world=game.world
    local want={{"flash",function(s) return world:object(LAKE,10).unseen and #s.pictures==1 end},
      {"swoop",function(s) return s.pictures[1] and s.pictures[1].flyer and s.pictures[1].flyer.shown end},
      {"away",function() return world:object(LAKE,8).unseen end}}
    P.observe=function()
      local show=game.motion
      if want[1] and show and show.pictures and want[1][2](show) then P.shot(table.remove(want,1)[1]) end
    end
    P.talk("up")
    P.observe=nil
    assert(#want==0,"Lance flies away on his Dragonite")
    assert(var(0x40A8)==1 and flag(484) and not shown(8) and not shown(10),"He is gone")
    P.shot("gone")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(P.at(CENTER,8,13) and p.spawn==9 and p.hp==p.maxHp,"Mahogany Center")
    assert(var(0x40A8)==1 and not flag(504) and Inventory.count(p,SCALE)==1,"Lance is in the shop")
  end}
  return phases
end
