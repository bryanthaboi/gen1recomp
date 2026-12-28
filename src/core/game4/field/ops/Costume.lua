-- What the player wears: the Rocket costume, the track suit of the Pokéathlon,
-- and the Ball held up at the counter of a Pokémon Center. 188, 189, 620, and
-- 187, which asks for it. 435 belongs to the walking poison, see ../Poison.lua.
-- Reference: pokeheartgold's player_avatar_actions.c and scrcmd_17.c.
local bit = require("bit")
local Actors = require("src.core.game4.Actors")
local Poison = require("src.core.game4.field.Poison")
local Travel = require("src.core.game4.field.Travel")
local Costume = {}

-- FLAG_SYS_ROCKET_COSTUME. Every script changes it together with the look, and
-- the original keeps both through doors, blackouts and saves.
local worn = "2409"
-- PLAYER_TRANSITION_*, as many as this looks at.
local walking, heal, rocket, rocketHeal, suit = 1, 2^8, 2^10, 2^11, 2^12
-- SPRITE_RHERO, SPRITE_BANZAIHERO and SPRITE_RBANZAIHERO, with the heroine's.
local costume, holds = {258,259}, {[heal]={200,201}, [rocketHeal]={260,261}}
-- SPRITE_PKTHHERO and SPRITE_PKTHHEROINE, for the Pokéathlon.
local athlete = {407,408}
-- PlayerGive and PlayerReceive move the arms up and down.
local give, receive = 102, 104

local function pick(p,pair) return pair[p.sprite == Actors.female and 2 or 1] end

function Costume.worn(p) return p.flags ~= nil and p.flags[worn] == true end

-- How the player looks, for the picture. world.pose is what a script put on
-- until it says otherwise, and the arms stay where the last movement left them.
function Costume.dress(game,hero)
  local p, pose = game.player, game.world.pose
  if not pose then
    if hero.sprite == p.sprite and Costume.worn(p) then hero.sprite = pick(p,costume) end
    return
  end
  -- A track suit is only clothes: whoever has it on walks as ever.
  if pose.suit then
    if hero.sprite == p.sprite then hero.sprite = pose.sprite end
    return
  end
  local moving
  for _,track in ipairs(game.events and game.events.tracks or {}) do
    if track.actor == p and (track.id == give or track.id == receive) then moving = track end
  end
  if moving then pose.frame, pose.tick = moving.id == receive and 1 or 0, moving.time
  elseif pose.tick then pose.tick = math.huge end
  hero.sprite, hero.frame, hero.runTick = pose.sprite, pose.frame or 0, math.min(pose.tick or 0,63)
end

Costume.ops = {
  -- The bits wait until 189 looks at them.
  [188]={"SetAvatarBits","h",run=function(s,bits)
    s.game.avatarBits = bit.bor(s.game.avatarBits or 0,bits)
  end},
  [189]={"UpdateAvatarState","",run=function(s)
    local game = s.game
    local bits = game.avatarBits or 0
    game.avatarBits = nil
    for _,one in ipairs({walking,heal,rocket,rocketHeal,suit}) do
      if bit.band(bits,one) ~= 0 then
        local pair = one == suit and athlete or holds[one]
        game.world.pose = pair and {sprite=pick(s.p,pair),suit=one == suit or nil} or nil
      end
    end
  end},
  -- PLAYER_STATE_*: 3 is the costume.
  [187]={"GetPlayerState","h",run=function(s,var)
    s:set(var,Costume.worn(s.p) and 3 or Travel.state(s.p))
  end},
  [620]={"RocketCostumeFlagAction","b",run=function(s,on) s:flag(tonumber(worn),on ~= 0) end},
  [435]=Poison.command,
}

return Costume
