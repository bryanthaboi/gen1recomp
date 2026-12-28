-- Seals: 133 to 135, 156, 278, 572, 580 and 850.
local Capsules=require("src.core.game4.BallCapsules")
-- From the Mystery Seal on they were never given out.
local released=77

return {ops={
  [133]={"GetSealQuantity","hh",run=function(s,id,to) s:set(to,Capsules.counts(s.p)[s:get(id)] or 0) end},
  [134]={"GiveOrTakeSeal","hh",run=function(s,id,count)
    count=s:get(count)
    Capsules.change(s.p,s:get(id),count<32768 and count or count-65536)
  end},
  -- Three draws. A seal is likelier the more of it there is room for, and the
  -- same one can come up again.
  [135]={"GiveRandomSeal","hhh",run=function(s,...)
    local all,places,room=Capsules.counts(s.p),{},0
    for id=1,released do room=room+Capsules.most-(all[id] or 0);places[id]=room end
    local drawn={}
    for i=1,3 do
      local given=0
      if i<=room then
        local roll
        repeat roll=math.random(0,room-1) until not drawn[roll]
        drawn[roll]=true
        for id=1,released do if roll<places[id] then given=id;break end end
        Capsules.change(s.p,given,1)
      end
      s:set((select(i,...)),given)
    end
  end},
  [156]={"OpenBallCapsuleEditor","",run=function(s)
    local game=s.game
    game.pc=require("src.core.game4.BallCapsuleEditor").new(game,function() game.pc=nil end)
    coroutine.yield("wait",0)
  end},
  -- No script of the game opens the seal shop. The stock changes with a number.
  [278]={"SealMart","h",run=function(s,stock)
    local game=s.game
    game.menu=require("src.core.game4.SealMart").new(game,function() game.menu=nil end,s:get(stock))
    game.fieldPanel=true
    coroutine.yield("wait",0)
  end},
  -- The PC asks this before it opens the capsule editor.
  [572]={"GetUniqueSealsQuantity","h",run=function(s,to) s:set(to,#Capsules.kinds(s.p)) end},
  [580]={"BufferSealName","bh",run=function(s,slot,id)
    s.buffers[slot+1]=s.game.dialogue:message(15,s:get(id))
  end},
  [850]={"BufferSealNamePlural","bh",run=function(s,slot,id)
    s.buffers[slot+1]=s.game.dialogue:message(16,s:get(id))
  end},
}}
