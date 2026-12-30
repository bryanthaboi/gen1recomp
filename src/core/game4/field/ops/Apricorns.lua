-- Apricorns from the trees, 623 to 625, and what Kurt makes of them, 735 to
-- 739. Reference: scrcmd_apricorn.c and apricorn_box.c.
local Aprijuice = require("src.core.game4.Aprijuice")
local Trees = require("src.core.game4.field.Trees")
local pause = coroutine.yield
local Apricorns = {}
-- sApricornBallItems, by the color of the Apricorn Box.
local balls = {[0]=493,498,494,497,496,492,495}

Apricorns.ops = {
  -- What is picked is gone, even if the box has no room for it.
  [623]={"AnimApricornTree","h",run=function(s,var)
    local tree = s.object
    local ripe = not Trees.picked(s.p,s.p.map,tree)
    if ripe then
      s:flush()
      pause("task",Trees.shake(s.game,tree))
    end
    s:set(var,ripe)
  end},
  [624]={"ApricornTreeGetApricorn","h",run=function(s,var) s:set(var,Trees.color(s.object)) end},
  [625]={"GiveApricornFromTree","hhh",run=function(s,color,quantity,var)
    local p, id = s.p, s:get(color)
    local count = Aprijuice.owned(p,id) + s:get(quantity)
    if count <= 99 then
      p.apricorns = p.apricorns or {}
      p.apricorns[tostring(id)] = count
    end
    s:set(var,count <= 99)
  end},
  -- Kurt takes one color at a time and keeps it until it is collected.
  [735]={"GetKurtApricornQuantity","h",run=function(s,var) s:set(var,s.p.kurt and s.p.kurt.quantity or 0) end},
  [736]={"ClearKurtApricorn","",run=function(s) s.p.kurt = nil end},
  [737]={"GetKurtBall","h",run=function(s,var) s:set(var,s.p.kurt and balls[s.p.kurt.apricorn] or 4) end},
  [738]={"CountApricorns","h",run=function(s,var)
    local total = 0
    for i = 0, 6 do total = total + Aprijuice.owned(s.p,i) end
    s:set(var,total)
  end},
  [739]={"LaunchApricornBoxForKurt","",run=function(s)
    local task = {}
    function task:update()
      if not self.open then
        self.open = true
        Aprijuice.kurt(s.game,function() self.over = true end)
      end
      return self.over
    end
    s:flush()
    pause("task",task)
  end},
}

return Apricorns
