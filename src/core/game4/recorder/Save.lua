-- What the Vs. Recorder keeps in the save: the colours of its screens, My Video
-- and in three more places videos of other players.
local Profile = require("src.core.game4.Profile")
local Recording = require("src.core.game4.battle.Recording")
local Save = {schemes=7,places=3}

local function owned(one)
  return type(one)=="table" and type(one.name)=="string" and type(one.number)=="string" and one.number:match("^%d+$")~=nil
    and #one.number==12 and (one.sprite==0 or one.sprite==97)
    and (one.profile==nil or type(one.profile)=="table") and Recording.valid(one.video)
end

function Save.valid(v)
  if type(v)~="table" or type(v.scheme)~="number" or v.scheme%1~=0 or v.scheme<0 or v.scheme>=Save.schemes then return false end
  if v.others~=nil then
    if type(v.others)~="table" then return false end
    for slot,one in pairs(v.others) do
      if slot~="1" and slot~="2" and slot~="3" or not owned(one) then return false end
    end
  end
  return v.video==nil or Recording.valid(v.video)
end

local function kept(p) return Profile.get(p,"recorder") end
function Save.video(p) return kept(p).video end
function Save.scheme(p) return kept(p).scheme end
function Save.paint(p,scheme) kept(p).scheme=scheme end

-- Whose video is in a place, 0 being the player's own.
function Save.subject(p,slot)
  local mine=kept(p)
  if slot==0 then return mine.video and {name=p.name,video=mine.video,mine=true} end
  return mine.others and mine.others[tostring(slot)]
end

function Save.delete(p,slot)
  local mine=kept(p)
  if (slot or 0)==0 then mine.video=nil elseif mine.others then mine.others[tostring(slot)]=nil end
end

function Save.has(p,number)
  for slot=1,Save.places do
    local one=Save.subject(p,slot)
    if one and one.number==number then return true end
  end
  return false
end

function Save.put(p,slot,subject,write)
  local mine,key=kept(p),tostring(slot)
  local others=mine.others or {}
  local last=others[key]
  mine.others=others
  others[key]={name=subject.name,number=subject.number,sprite=subject.sprite,profile=subject.profile,video=subject.video}
  if Save.valid(mine) and write() then return true end
  others[key]=last
  return false
end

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
