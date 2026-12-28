-- The Safari Zone: 447, 716 to 721, 791, 792 and 822 to 824.
local Calls = require("src.core.game4.Calls")
local Maps = require("src.core.game4.Maps")
local Rules = require("src.core.game4.battle.Rules")
local Place = require("src.core.game4.safari.Place")
local Zone = require("src.core.game4.safari.Zone")
local modified = 0x99D -- something was changed in the Area Customizer
local tests = {[0]=74, 27} -- Geodude, then Sandshrew

-- Opens a screen of its own and waits for what it answers.
local function ask(s, name, ...)
  local game, answer = s.game, nil
  s:flush()
  game.menu = require("src.core.game4.safari."..name).new(game, function(value)
    game.menu, answer = nil, value
  end, ...)
  game.fieldPanel = true
  coroutine.yield("task", {update=function() return true end})
  return answer
end

-- Caught here by the player, who still has it along. An Egg that hatched here
-- doesn't count.
local function passed(p, number)
  local place = Maps.all[Zone.map].section
  for _, mon in ipairs(p.party) do
    if not mon.egg and mon.species == tests[number] and Rules.isPlayerOT(p, mon)
        and (mon.eggLocation or 0) == 0 and mon.metLocation == place then return true end
  end
  return false
end

return {ops={
  [447]={"SafariZoneAction","bb",run=function(s, action, set)
    s:flush()
    if action == 0 then Zone.enter(s.cart, s.p, set)
    elseif action == 1 then Zone.leave(s.cart, s.p) end
  end},
  [716]={"LaunchSafariAreaCustomizer","",run=function(s)
    Zone.state(s.cart, s.p)
    s:flag(modified, ask(s, "Customizer") == true)
  end},
  [717]={"StartSafariDecoration","h",run=function(s, to)
    s:set(to, ask(s, "Decoration", Place.spots(s.game.world, s.p)) or 255)
  end},
  [718]={"BufferSafariZoneObjectName","bh",run=function(s, slot, id)
    s.buffers[slot+1] = s.game.dialogue:message(430, 14+s:get(id))
  end},
  [719]={"GetFacingSafariObject","hh",run=function(s, to, index)
    local id, at = Place.facing(s.game.world, s.p)
    s:set(to, id)
    s:set(index, at)
  end},
  [720]={"RemoveSafariObject","h",run=function(s, index) Place.remove(s.game.world, s.p, s:get(index)) end},
  [721]={"CheckSafariObjectPlacement","h",run=function(s, to) s:set(to, Place.check(s.game.world, s.p)) end},
  [791]={"CheckSafariZoneChallengeCompleted","bh",run=function(s, number, to) s:set(to, passed(s.p, number)) end},
  -- From now on Baoba counts his three hours.
  [792]={"UpdateSafariZoneIGT","",run=function(s)
    Zone.state(s.cart, s.p).told = Calls.minutes(s.p)
  end},
  -- A friend's Safari Zone only comes by wireless, so nobody has one.
  [822]={"CustomSafariLinkExchange","",run=function() end},
  [823]={"BufferSafariLinkLeaderName","h",run=function(s, slot) s.buffers[s:get(slot)+1] = "" end},
  [824]={"CheckSafariZoneLinked","h",run=function(s, to) s:set(to, 0) end},
}}
