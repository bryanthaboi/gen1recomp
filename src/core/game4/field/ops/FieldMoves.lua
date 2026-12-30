-- Field moves: 177, 179, 180, 182, 183 and 400.
return {ops={
  -- Both go the way the player looks. So does Whirlpool (182).
  [177]=require("src.core.game4.field.tiles.Climb").command,
  [179]=require("src.core.game4.field.tiles.Waterfall").command,
  -- The script waits for the landing.
  [180]={"FlyWarp","hhh",run=function(s,map,x,z)
    coroutine.yield("task",require("src.core.game4.field.Fly").warp(s.game,map,s:get(x),s:get(z)))
  end},
  -- The banner with the Pokémon that is about to use its move.
  [183]={"PlayFieldMoveCutIn","h",run=function(s,slot)
    local mon=s.p.party[s:get(slot)+1]
    if not mon then return end
    coroutine.yield("task",require("src.core.game4.field.Show").start(s.game,function(show)
      require("src.core.game4.field.CutIn").banner(show,mon)
    end))
  end},
  [182]=require("src.core.game4.field.Whirlpool").command,
  -- FLAG_STRENGTH_ACTIVE. action is 0 to clear, 1 to set and 2 to ask.
  [400]={"StrengthFlagAction",read=function(reader)
    local action=reader.b()
    return action,action==2 and reader.h() or nil
  end,run=function(s,action,to)
    if action==2 then s:set(to,s.p.flags["2402"]==true)
    else s:flag(2402,action==1 or nil) end
  end},
}}
