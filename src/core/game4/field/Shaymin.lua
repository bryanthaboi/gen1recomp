-- A Shaymin that flies folds up in the evening (FieldSystem_
-- HandleMinutesPassed). If it is the one that follows, leaves whirl around it
-- while it does (event_cutscene_shaymin.c, field_shaymin_form_change.c).
local Forms = require("src.core.game4.Forms")
local Roster = require("src.core.game4.battle.Roster")
local Shaymin = {}
local EFFECT, TICKS = {0xA8, 0xA6}, 45

-- That many minutes of real time went by. Phone.lua counts them.
function Shaymin.pass(game, minutes, now)
  local p = game.player
  local some
  for _, record in ipairs(p.party or {}) do some = some or record.species == 492 and record.form == 1 end
  if not some then return end
  local first = p.party[Roster.first(p) or 1]
  local flies = first and first.species == 492 and first.form == 1
  if not Forms.night(game.cart, p, minutes, now) then return end
  Roster.sync(p)
  -- The one on the map still flies. As soon as the player stands still a
  -- scene of its own tells about it (std_revert_shaymin).
  if flies and game.follower then game.flying = 1 end
end

function Shaymin.land(game)
  if not game.flying then return false end
  local p = game.player
  local first = p.party[Roster.first(p) or 1]
  if not game.follower or not first or first.species ~= 492 or first.form == 1 then
    game.flying = nil
    return false
  end
  return game.events:begin(2064) == true
end

-- The model on the screen changes a little later than the record.
function Shaymin.whirl(game)
  if not game:followerVisible() then
    game.flying = nil
    return {update=function() return true end}
  end
  return require("src.core.game4.field.Show").start(game, function(show)
    require("src.core.game4.field.Sound").effect(game, 2320)
    local Effect = require("src.core.game4.field.Effect")
    Effect.play(show, game.follower, "a/1/0/3", 0x84, EFFECT, TICKS, function(tick)
      if tick == 4 then game.flying = nil end
    end)
    game.flying = nil
  end)
end

return Shaymin
