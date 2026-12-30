-- The launcher and the in-game mixer must show the same level from boot,
-- even before the player has adjusted either slider for this cartridge.
local Volume = {}
local keys = {
  [4]={musicVol="heartgoldMusicVol",sfxVol="heartgoldSfxVol"},
  soulsilver={musicVol="soulsilverMusicVol",sfxVol="soulsilverSfxVol"},
  [5]={musicVol="blackMusicVol",sfxVol="blackSfxVol"},
}

function Volume.key(gen,channel,version)
  local mixer=gen==4 and keys[version] or keys[gen]
  return mixer and mixer[channel] or channel
end

function Volume.get(opts,gen,channel,version)
  local value=opts[Volume.key(gen,channel,version)]
  if value~=nil then return value end
  -- Older installations often mute the shared chip player completely.
  -- Black has its own DS mixer. Keep an explicit Black mute, including 0.
  if gen==5 and opts.musicVol==0 and opts.sfxVol==0 then return 4 end
  return opts[channel] or 7
end

return Volume
