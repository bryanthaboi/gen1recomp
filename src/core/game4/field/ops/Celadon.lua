-- Celadon and Cycling Road: 186, 425, 538 and 540.
local sayings,bank=32,290

-- The sayings the player has learnt, by their number in the bank. Letters can
-- be written with them. p.sayings is a field of Mail.lua's too.
local function missing(p)
  local known,left={},{}
  for _,n in ipairs(p.sayings or {}) do known[n]=true end
  for n=0,sayings-1 do if not known[n] then left[#left+1]=n end end
  return left
end

return {ops={
  [186]={"SetBikeStateLock","b",run=function(s,on) s.game.bikeLocked=on~=0 or nil end},
  [425]={"ShowCertificate","h",run=function(s,id)
    local game,done=s.game,false
    game.menu=require("src.core.game4.Certificate").new(game,s:get(id),function()
      game.menu,game.fieldPanel=nil,nil
      done=true
    end)
    game.fieldPanel=true
    coroutine.yield("task",{update=function() return done end})
  end},
  [538]={"UnlockRandomTrendySaying","hh",run=function(s,to,slot)
    local p,left=s.p,missing(s.p)
    if #left==0 then return s:set(to,0xffff) end
    local n=left[math.random(#left)]
    p.sayings=p.sayings or {}
    p.sayings[#p.sayings+1]=n
    s:set(to,n)
    s.buffers[s:get(slot)+1]=s.game.dialogue:message(bank,n)
  end},
  [540]={"CheckAllTrendySayingsUnlocked","h",run=function(s,to) s:set(to,#missing(s.p)==0) end},
}}
