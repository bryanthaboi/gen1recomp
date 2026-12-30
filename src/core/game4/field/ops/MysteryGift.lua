-- 489: the deliveryman in a Poké Mart who has the Mystery Gifts. Scripts 10200
-- and 10203 look whether he is there, and 10201 is what he says.
local MysteryGift = require("src.core.game4.MysteryGift")

return {ops={
  [489]={"MysteryGift",read=function(r)
    local action = r.h()
    if action >= 1 and action <= 3 then return action, r.h() end
    if action == 5 or action == 6 then return action, r.h(), r.h() end
    return action
  end,run=function(s,action,to,number)
    local p = s.p
    local gift, slot = MysteryGift.next(p)
    if action == 1 then return s:set(to, gift and 1 or 0) end
    if action == 2 then return s:set(to, gift and gift.kind or 0) end
    -- The rest only comes after the first said yes. 0, 7 and 8 open and close
    -- the records of the original.
    if not gift then return end
    if action == 3 then s:set(to, MysteryGift.fits(p,gift) and 1 or 0)
    elseif action == 4 then
      s:flush()
      MysteryGift.give(s.cart, p, slot, function(var,value) s:set(var,value) end)
    elseif action == 5 or action == 6 then
      local bank, message, words = MysteryGift.message(s.game.dialogue, p, gift, action == 5)
      s.buffers[1], s.buffers[2] = words[1], words[2]
      s:set(to, bank)
      s:set(number, message)
    end
  end},
}}
