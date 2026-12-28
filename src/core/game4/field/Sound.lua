-- Field screens can also run without an audio device (e.g. ROM tests).
-- Keep playback on the owning game's Audio instance, including submenus.
local Forms = require("src.core.game4.Forms")
local Sound = {select=1500, cancel=2368, prompt=1508}

function Sound.effect(screen,id,pitch,level)
  local audio=screen.audio
  if audio and audio.effect then return audio:effect(id,pitch,level) end
end

-- who is a species, or a Pokémon in one of its forms.
function Sound.cry(screen,who,mode)
  local audio=screen.audio
  if audio and audio.cry and who then return audio:cry(Forms.voice(who),mode) end
end

-- field_control.c sSoundplateSounds and volume tables. Volumes
-- are DS units.
local plates = {
  [0]={2132,64,96,127}, -- running water
  [1]={2134,46,96,127}, -- windmill
  [2]={2133,46,96,127}, -- seashore
  [3]={2135,64,96,127}, -- tower pillar
  [4]={2144,46,64,96}, -- whirlpool
  [5]={2143,64,96,108}, -- waterfall
  [6]={2145,46,96,108}, -- magma
  [7]={2147,46,96,127}, -- the crowd of the Pokéathlon Dome
  [10]={2141,46,96,127}, -- generators of the Rocket hideout
  [12]={2153,46,96,127}, -- strong wind on the roof of the Bell Tower
  [14]={2146,64,96,127}, -- the fountain of the National Park
  [15]={2150,46,96,127}, -- electric gates of Vermilion Gym
  [13]={2136,46,96,127}, -- the Power Plant with power
}
local music = {[0]=96,64,32}
function Sound.ambient(game)
  local p,audio=game.player,game.audio
  if not audio or not audio.ambient or not game.world or not game.world.soundplate then return end
  local kind,range=game.world:soundplate(p.map,p.x,p.z)
  local row=plates[kind]
  -- With the water off in Cianwood Gym its plates do nothing at all.
  if kind==5 and p.map==139 and p.flags["2433"] then return end
  -- The same goes for Vermilion Gym once both gates are off.
  if kind==15 and p.map==365 and p.flags["2470"] then return end
  -- Nor do those by the generators once the Rockets are gone. The music stays
  -- as quiet as it was until the player steps off them.
  if kind==10 and p.flags["202"] then return audio:ambient(false) end
  if row and music[range] then audio:ambient(row[1],row[range+2],music[range])
  else audio:ambient(nil) end
end

function Sound.update(game)
  if game.previewCry and game.time>=game.previewCry.at then
    Sound.cry(game,game.previewCry.species)
    game.previewCry=nil
  end
  local naming=game.namingScreen
  if naming and naming.pageSoundAt and game.time>=naming.pageSoundAt then
    game:effect(1690)
    naming.pageSoundAt=nil
  end
end

-- PlayerAvatar_PlayTerrainSounds and sPlayerFootstepSounds. The high
-- seven permission bits select a surface independently of the behavior.
local surfaces = {[0]=2156,2157,2154,2166,2167,2158,2160,2161,
  2162,2158,2163,2160,2165,2164,1515,1514}
local wet = {[22]=1600,[29]=1600,[23]=1601,[164]=1620}
function Sound.step(game,dest,running)
  local p=game.player
  local here=(game.world:tile(p.map,p.x,p.z) or 0)%256
  local tile=game.world:tile(dest.map,dest.x,dest.z) or 0
  local there=tile%256
  if wet[here] then game:effect(wet[here]) end
  if here==3 or there==3 then game:effect(1618) end
  if here==2 or there==2 then game:effect(2167) end
  if p.travel or here==2 or here==3 or here==22 or here==23 or here==29 then return end
  local surface=math.floor(tile/256)%128
  if surface==0 and running then surface=1 end
  -- The player alternates audible and silent footfalls. A twig snaps
  -- every step, and starting again from rest resets the alternation.
  if surface==3 or not game.stepUntil or game.time>game.stepUntil then
    game.skipStep=false
  end
  if not game.skipStep and surfaces[surface] then game:effect(surfaces[surface]) end
  game.skipStep=not game.skipStep
  game.stepUntil=game.time+game.motion.duration+0.1
end

return Sound
