-- Phases: anglers strength ice
-- Mahogany Town to the far side of the Ice Path: Route 44 with its trainers,
-- HM07 on the ice, a boulder down its hole with Strength, the floors below and
-- the Kimono Girl at the exit. Starts in Mahogany once the Radio Tower is free
-- (which ends the scene at the edge of town), and ends before the way out to
-- Blackthorn City.
local Fighter=require("tests.drivers.heartgold_route.fighter")
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local CENTER,MART,ROUTE=246,79,46
local ONE,B1F,B2F,B3F=120,237,238,239
local HM04,HM07,STRENGTH=423,426,"2402"

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function rock(id)
    local o=game.world:object(B1F,id)
    return o.x..","..o.z..(o.hidden and " gone" or "")
  end
  -- Watches something that only lasts a moment.
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  -- Pushes boulder 0 one tile from behind it. The first press may only turn.
  local function push(dir,x,z,where)
    walk(B1F,x,z)
    local before=rock(0)
    for _=1,3 do
      P.press(dir)
      if rock(0)~=before then break end
    end
    assert(rock(0)==where and P.at(B1F,x,z),("Pushed %s from %s: %s"):format(dir,before,rock(0)))
  end
  local phases={}
  phases.anglers={needs=function()
    assert(var(0x407A)==1 and p.badges>=7 and Profile.hasBadge(p,6),"Nobody sends the player back in the east of Mahogany")
  end,run=function()
    walk(CENTER,8,13,"up")
    if Fighter.supply(p)<6 then
      P.stock(MART,4,6,"left",{drinks=8,cures={},revive=true})
      walk(CENTER,8,13,"up")
    end
    for i,id in ipairs({405,125,124,408,407,406,137}) do
      P.beat(ROUTE,id)
      if i==1 then P.shot("route44") end
      if i==4 then walk(CENTER,8,13,"up") end
    end
    walk(CENTER,8,13,"up")
    walk(ONE,11,57)
    P.shot("icepath")
    -- The scientist dropped it where he doesn't dare to walk.
    P.trigger(ONE,47,6)
    assert(var(0x4100)==0,"HM07 still lies there")
    walk(ONE,46,10,"right")
    assert(Inventory.count(p,HM07)==1 and flag(1111),"HM07")
    P.shot("hm07")
    walk(ONE,46,7,"right")
    assert(var(0x4100)==1,"The scientist gives it away")
    walk(B1F,6,20)
  end,after=function()
    assert(P.at(B1F,6,20) and Inventory.count(p,HM07)==1 and var(0x4100)==1,"On B1F with HM07")
    assert(rock(0)=="10,13" and not flag(490) and flag(494),"The boulders are upstairs")
  end}
  phases.strength={needs=phases.anglers.after,run=function()
    P.equip(HM04)
    walk(B1F,10,14,"up")
    assert(flag(STRENGTH),"Strength is in use")
    moment("push",function() return game.motion and game.motion.boulder and game.motion.time>8 end)
    push("up",10,14,"10,12")
    seen("the boulder on its way")
    push("up",10,13,"10,11")
  end,after=function()
    -- It is saved where it lies, and Strength with it.
    assert(P.at(B1F,10,13) and rock(0)=="10,11" and flag(STRENGTH) and not flag(490),"Half way to the hole")
  end}
  phases.ice={needs=phases.strength.after,run=function()
    push("up",10,12,"10,10")
    push("up",10,11,"10,9")
    P.shot("turn")
    push("right",9,9,"11,9")
    moment("fell",function() return rock(0)=="11,10 gone" and game.dialog end)
    push("down",11,8,"11,10 gone")
    seen("the boulder falling")
    assert(flag(490) and not flag(494),"It is on the floor below")
    walk(B2F,26,11)
    assert(not flag(STRENGTH),"Strength ends at the stairs")
    P.shot("below")
    -- The fallen boulder is the only thing to stop beside.
    walk(B3F,5,12)
    P.shot("b3f")
    walk(B2F,50,6)
    walk(B1F,27,41)
    P.shot("far")
    walk(ONE,55,21)
    walk(ONE,55,28)
    P.shot("kimono")
    P.talk("down")
    assert(var(0x40E8)==1 and flag(569),"The Kimono Girl is free again")
    P.shot("free")
    walk(ONE,55,38)
  end,after=function()
    assert(P.at(ONE,55,38) and var(0x40E8)==1 and flag(490) and not flag(494),"Before the exit to Blackthorn City")
  end}
  return phases
end
