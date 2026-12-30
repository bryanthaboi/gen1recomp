-- Flash: 181, 401 and 728. The cave that it lights is in Weather and Scene.
return {ops={
  -- The script waits 42 updates by itself while the screen turns white and the
  -- light around the player grows.
  [181]={"FlashEffect","",run=function(s) s.game.world.flashing=s.game.time end},
  -- FLAG_SYS_FLASH. action is 0 to clear, 1 to set and 2 to ask.
  [401]={"FlashAction",read=function(reader)
    local action=reader.b()
    return action,action==2 and reader.h() or nil
  end,run=function(s,action,to)
    if action==2 then s:set(to,s.p.flags["2419"]==true)
    else s:flag(2419,action==1 or nil) end
  end},
  -- The partner turns white and back, step sixteenths at a time with period
  -- updates in between (Task_FollowMonFlash).
  [728]={"FollowMonFlash","bb",run=function(s,step,period)
    local game=s.game
    if step==0 or not game:followerVisible() then return end
    coroutine.yield("task",require("src.core.game4.field.Show").start(game,function(show)
      require("src.core.game4.field.Glow").play(show,step,period)
    end))
  end},
}}
