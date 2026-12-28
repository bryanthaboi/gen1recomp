-- Kanto's radio: 779 and 814.

-- What a script can hear on the radio (GetRadioMusicPlayingSeq), with the
-- Game Boy versions of the same songs: the march, the lullaby, Hoenn's and
-- Sinnoh's sounds, the Poké Flute and the Unown.
local kinds={[1100]=1,[1312]=1,[1099]=2,[1311]=2,[1169]=3,[1170]=4,[1102]=5,[1314]=5,[1101]=6}

return {ops={
  -- Radio.lua sets audio.radio, also without sound. Other music clears it.
  [779]={"RadioMusicIsPlaying","hh",run=function(s,kind,to)
    s:set(to,(kinds[s.game.audio.radio] or 0)==s:get(kind))
  end},
  -- The water of Cerulean Gym keeps the Gym's music until the player leaves
  -- (see Travel.lua).
  [814]={"SetFlag99A","",run=function(s) s.p.flags["2458"]=true end},
}}
