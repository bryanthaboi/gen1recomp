-- Songs that a story puts in the place of a map's own while its flag is set
-- (sMusicOverrideMap in sys_flags.c). Numbers from constants/sndseq.h.
local MapMusic = {}

local contest, cerulean, bridge, palPark, takeover = "2451","2452","2453","2457","2459"
local songs = {
  [96]={contest,1091}, [102]={contest,1090}, [104]={contest,1090},
  [427]={cerulean,1112}, [28]={bridge,1112}, [109]={palPark,1159},
}
-- The Radio Tower with its lift.
for _,map in ipairs({112,186,187,188,189,190,447}) do songs[map] = {takeover,1094} end

-- The song's number, or nil for the map's own. In the Hall of Fame the map's
-- load script stops the music, and nothing may bring it back.
function MapMusic.of(p,map)
  if map==306 then return "silence" end
  local row = songs[map]
  return row and p and p.flags[row[1]] and row[2] or nil
end

return MapMusic
