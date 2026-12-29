-- Phases: hiker beast town
-- From Olivine City over Route 42 to Mahogany Town: the hiker with HM04, and
-- Suicune once more. Ends in Mahogany's Center.
local Inventory=require("src.core.game4.Inventory")
local ROUTE,TOWN,CENTER,GYM=44,87,246,397
local HM04,CANDY=423,504

return function(game,P)
  local p,walk=P.player,P.walk
  local function count(id) return Inventory.count(p,id) end
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id then return true end end
    return false
  end
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  local phases={}
  phases.hiker={needs=function()
    assert(p.map==226 and p.badges>=5 and var(0x4091)==0 and count(HM04)==0,"The Mineral Badge, and nothing more")
  end,run=function()
    walk(81,8,13,"up")
    P.stock(79,4,6,"left",{drinks=9,cures={"paralyze"},revive=true})
    walk(ROUTE,430,174)
    local f
    moment("bump",function()
      f=game.follower
      return p.map==ROUTE and (p.jump or 0)>10 and f and f.x<p.x and (f.jump or 0)>10
    end)
    P.trigger(ROUTE,434,174)
    seen("the partner leaping back too")
    assert(P.at(ROUTE,432,174) and game.follower.x==431,"Bumped back by two")
    P.shot("hm04")
  end,after=function()
    assert(count(HM04)==1 and flag(669) and var(0x4091)==1 and not shown(10),"HM04 from the hiker")
  end}
  phases.beast={needs=function()
    phases.hiker.after()
    assert(var(0x4092)==1 and not flag(670),"Suicune waits")
  end,run=function()
    -- It stands behind a small tree.
    walk(ROUTE,460,180,"down")
    moment("suicune",function() return p.map==ROUTE and game.world:object(ROUTE,11).hop or p.x==460 and p.z<181 end)
    P.trigger(ROUTE,460,181)
    assert(P.at(ROUTE,461,177),"Eusine")
    P.shot("gone")
  end,after=function()
    assert(var(0x4092)==0 and var(0x4070)==1 and var(0x4071)==1 and flag(670) and flag(675),"Suicune is far away")
    assert(p.map==ROUTE and not shown(11) and not shown(12),"Nobody is left")
  end}
  phases.town={needs=phases.beast.after,run=function()
    walk(CENTER,8,13,"up")
    for _,id in ipairs({123,129,134}) do P.beat(ROUTE,id) end
    walk(CENTER,8,13,"up")
    local money=p.money
    walk(TOWN,539,175,"right")
    assert(count(CANDY)==1 and p.money==money-200,"A RageCandyBar")
    P.shot("candy")
    P.trigger(TOWN,540,176)
    assert(count(CANDY)==1 and p.money==money-200 and P.at(TOWN,539,176),"One is enough, but nobody goes east")
    walk(TOWN,524,185)
    assert(shown(2) and not P.reachable(GYM,8,13),"The Gym is guarded")
    P.shot("gym")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(P.at(CENTER,8,13) and p.spawn==9 and p.hp==p.maxHp and not p.travel,"Mahogany Center")
    assert(var(0x4134)<4 and var(0x40A8)==0,"Before the Lake of Rage")
  end}
  return phases
end
