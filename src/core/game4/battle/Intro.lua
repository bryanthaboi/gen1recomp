-- Which opening a battle has, and which song (battle_intro_config.c). Effects
-- have the numbers they have on the cartridge:
--   0 to 5    wild Pokémon by terrain, 34 to 36 the legendary ones
--   6 to 11   trainers by terrain, 12 to 27 Gym Leaders, 28 the rival
--   29 to 33  the Elite Four and Lance
--   37, 38    the Battle Frontier, and every double battle
--   39 to 44  Team Rocket, 45 the Kimono Girls, 46 Red
-- An odd one of the first twelve is for the night.
local Kimono=require("src.core.game4.battle.IntroKimono")
local Leader=require("src.core.game4.battle.IntroLeader")
local League=require("src.core.game4.battle.LeagueIntro")
local Rocket=require("src.core.game4.battle.IntroRocket")
local Trainer=require("src.core.game4.battle.IntroTrainer")
local Transition=require("src.core.game4.battle.Transition")
local Intro={}

-- Class 119 is the rival before he gives his name.
local classes={
  [66]=12,[67]=13,[70]=14,[72]=15,[74]=16,[75]=17,[73]=18,[76]=19,
  [98]=20,[103]=21,[104]=22,[105]=23,[106]=24,[107]=25,[108]=26,[110]=27,
  [23]=28,[119]=28,[87]=29,[89]=30,[112]=31,[88]=32,[86]=33,
  [55]=39,[62]=39,[118]=40,[117]=41,[116]=42,[114]=43,[124]=44,[47]=45,[109]=46,
}
local terrains={[7]=2,[5]=4}

-- These keep their own even with two on each side.
local function solid(effect) return effect>=39 end

function Intro.effect(battle,hour)
  local trainer=battle.trainer
  local own=trainer and classes[trainer.class]
  if battle.frontier then return battle.double and 38 or 37 end
  if own and solid(own) then return own end
  if battle.double then return 38 end
  if own then return own end
  local night=hour>=20 or hour<4
  return (terrains[battle.terrain] or 0)+(night and 1 or 0)+(trainer and 6 or 0)
end

-- Two trainers at once have the music of ordinary ones, whoever they are.
function Intro.song(battle)
  local trainer=battle.trainer
  local own=classes[trainer.class]
  if battle.double and own and not solid(own) then return 1117 end
  return trainer.battleMusic
end

-- nil for the battles that begin some other way: those of single wild Pokémon
-- (Transition.lua) and Red's.
function Intro.new(game,battle)
  local trainer=battle.trainer
  local effect=Intro.effect(battle,os.date("*t").hour)
  if Trainer.effects[effect] then return Trainer.new(game,effect) end
  if not trainer then return end
  if Leader.effects[effect] then
    local rival=effect==28 and (game.player.rivalName or "???")
    return Leader.new(game,effect,rival or trainer.name)
  elseif Rocket.effects[effect] then return Rocket.new(game,effect,trainer.name)
  elseif effect==45 then return Kimono.new(game)
  elseif effect<=33 then
    local upper,lower=Transition.still(game)
    return League.new(game,trainer,function(source) return source==game.canvas and upper or lower end)
  end
end

return Intro
