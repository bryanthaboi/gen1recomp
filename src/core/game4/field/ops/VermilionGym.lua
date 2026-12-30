-- The bins in Vermilion Gym: 320 to 323.
local Gym=require("src.core.game4.VermilionGym")
return {ops={
  [320]={"VermilionGymInit","",run=function(s) Gym.reset(s.p) end},
  [321]={"VermilionGymLockAction","bb",run=function(s,gate,shut)
    s:flush()
    coroutine.yield("task",Gym.lock(s.game,gate,shut~=0))
    -- With both gates off the script stops their hum next.
    local audio=s.game.audio
    if gate==1 and audio and audio.ambient then audio:ambient(false) end
  end},
  [322]={"VermilionGymCanCheck","bh",run=function(s,bin,to) s:set(to,Gym.search(s.p,bin)) end},
  [323]={"ResampleVermilionGymCans","",run=function(s) Gym.resample(s.p) end},
}}
