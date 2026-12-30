-- Moves that change the weather or what holds for the whole field, or that
-- depend on it.
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Carry = require("src.core.game4.battle.Carry")
local Field = require("src.core.game4.battle.Field")
local Holding = require("src.core.game4.battle.Holding")
local Words = require("src.core.game4.battle.Words")

-- The rock that makes each last longer.
local rocks={hail=110,sand=111,sun=112,rain=113}
local function call(weather,words)
  return {status=function(a)
    -- What counts is the weather that is there, even if Cloud Nine hides it.
    -- Only Hail goes over the endless kind of itself.
    if (a.battle and a.battle.weather or a.weather)==weather
        and not (weather=="hail" and a.battle and not a.battle.field.weatherTurns) then return "Failed.",796 end
    if a.battle then
      a.battle.weather,a.battle.field.weatherTurns=weather,5+(Holding.has(a.user,rocks[weather]) or 0)
    end
    return words,{id=Field.begins[weather]}
  end}
end

local shapes={rain=11,sand=5,sun=10,hail=15}

return {
  [115]=call("sand","A sandstorm kicked up!"),
  [136]=call("rain","It started to rain!"),
  [137]=call("sun","The sunlight turned harsh!"),
  [152]={accuracy=function(a,value) -- Thunder
    if a.weather=="rain" then return 0 end
    return a.weather=="sun" and 50 or value
  end,after=function(a) return Ailments.give(a,"paralyze") end},
  [164]=call("hail","It started to hail!"),
  [203]={before=function(a) -- Weather Ball
    if a.weather then
      a.move=setmetatable({type=shapes[a.weather] or a.move.type,power=a.move.power*2},{__index=a.move})
    end
  end},
  [215]={status=function(a) -- Gravity
    local field=a.battle and a.battle.field or {}
    if (field.gravity or 0)>0 then return "Failed.",796 end
    local lines={{"Gravity intensified!",997}}
    for _,mon in ipairs(a.battle and a.battle:_bySpeed() or {a.user,a.target}) do
      local volatile=mon.volatile
      local risen,high=volatile.risen,not volatile.risen and Carry.away(mon)=="air"
      if high then Carry.stop(mon) end
      volatile.risen=nil
      -- An Iron Ball or Roost makes no difference to what is said.
      if mon.hp>0 and (risen or high or not volatile.suppressed and not volatile.rooted
          and (mon.ability==Abilities.LEVITATE or mon.primary==2 or mon.secondary==2)) then
        lines[#lines+1]={mon.name.." couldn't stay airborne because of gravity!",998,mon}
      end
    end
    field.gravity=5
    return Words.several(lines)
  end},
  [259]={status=function(a) -- Trick Room
    local field=a.battle and a.battle.field or {}
    local on=(field.trickRoom or 0)<=0
    field.trickRoom=on and 5 or nil
    if a.battle then a.battle:_reorder() end
    if on then return a.user.name.." twisted the dimensions!",1070,a.user end
    return a.user.name.." restored the twisted dimensions!",1073,a.user
  end},
}
