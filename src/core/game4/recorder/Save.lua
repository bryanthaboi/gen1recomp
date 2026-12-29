-- What the Vs. Recorder keeps in the save: the colours of its screens and My
-- Video. The cartridge has three more places for videos of other players,
-- which only the Global Terminal can fill. They stay empty.
local Profile = require("src.core.game4.Profile")
local Recording = require("src.core.game4.battle.Recording")
local Save = {schemes=7}

function Save.valid(v)
  if type(v)~="table" or type(v.scheme)~="number" or v.scheme%1~=0 or v.scheme<0 or v.scheme>=Save.schemes then return false end
  return v.video==nil or Recording.valid(v.video)
end

local function kept(p) return Profile.get(p,"recorder") end
function Save.video(p) return kept(p).video end
function Save.scheme(p) return kept(p).scheme end
function Save.paint(p,scheme) kept(p).scheme=scheme end
function Save.delete(p) kept(p).video=nil end

-- What a video is called after, by the desk's number and its kind of
-- challenge (BattleRecord_Save's caller). The names are in bank 13 from 132.
local types={
  {[0]=15,16,17,17,15,15,17}, -- Tower
  {[0]=18,19,20,20},          -- Factory, level 50
  {[0]=21,22,23,23},          -- Factory, any level
  {[0]=27,28,29,29},          -- Castle
  {[0]=24,25,26,26},          -- Hall
  {[0]=30,31,32,32},          -- Arcade
}
function Save.type(place,mode) return types[place] and types[place][mode] or 15 end

-- Puts a battle in the place of the last one. write is what saves the game.
-- False if that fails, and then the last one is still there.
function Save.keep(p,video,place,mode,streak,write)
  if not video then return false end
  local mine,last=kept(p),kept(p).video
  video.type,video.streak=Save.type(place,mode),math.max(0,math.min(9999,streak))
  mine.video=video
  if Save.valid(mine) and write() then return true end
  mine.video=last
  return false
end

return Save
