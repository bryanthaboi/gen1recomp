-- Battles between friends, from the six ways of the Wi-Fi Club
-- (src/wifi_club/wifi_club_app.c:4760) to how they ended.
local Caps = require("src.online.union.Caps")
local Duel = require("src.core.game4.battle.Duel")
local Exchange = require("src.battle.duel.Exchange")
local Fight = require("src.core.game4.frontier.Fight")
local Strings = require("src.core.Strings")
local Theme = require("src.core.game4.battle.Theme")
local Match = {}

Match.LEVELS = {[0]=false, 50, 100, false, 50, 100}

function Match.double(rule) return rule >= 3 end

-- Changed numbers of Pokémon, moves or items would set the two games apart.
function Match.closed(game)
  return Caps.gameplayMods(game) and Strings.get(Caps.MODS_TEXT) or nil
end

-- Answers what the other game hears of the party and the same as records, or
-- nil when there are too few.
function Match.gather(game, rule)
  local p, team, names = game.player, {}, {}
  for _, mon in ipairs(p.party) do
    if not mon.egg then
      team[#team+1] = Duel.entry(game.cart, p, mon, Match.LEVELS[rule] or nil)
      names[#team] = mon.nickname
    end
  end
  if #team < (Match.double(rule) and 2 or 1) then return nil end
  return team, assert(Duel.team(game.cart, team, names))
end

-- got is what the server says of the match. ended hears "won", "lost", "draw",
-- "gone" when the other left, or "broken".
function Match.start(game, live, rule, got, mine, words, ended)
  local theirs = Duel.team(game.cart, got.rival.team)
  if not theirs or Match.double(rule) and #theirs < 2 then return ended("broken") end
  local p = game.player
  local battle
  battle = Duel.make(game.cart, Fight.loan(p, mine), {double=Match.double(rule), seed=got.seed, words=words,
    trainer=Duel.rival(game.cart, got.rival.name, got.rival.look == 1 and 1 or 0, theirs),
    exchange=Exchange.new(live:link(got.match), got.seat)}, function(result)
    game.battle = nil
    local how = battle.duel.broken == "gone" and "gone" or result
    require("src.online.global.Tally").battle(4, p, "far", how)
    ended(how)
  end)
  battle.tally = p
  battle.game, battle.audio, battle.hud = game, game.audio, game.hud
  game.battle = battle
  if game.audio then game.audio:play(Theme.here(p, battle.trainer.battleMusic)) end
  battle:intro()
  require("src.core.game4.Lifecycle").battleStarted(battle)
  return battle
end

return Match
