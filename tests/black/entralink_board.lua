-- Begin with independent copies of the saved visitor and host from
-- entralink.lua. Keep changing the same two game profiles across reloads.
local mission=require("tests.black.entralink_mission")

-- English Black save block 0x35 (IntrudeSave). The visitor earns levels
-- and records wins. The adventurer's tree holds the six completion marks.
local function record()
  local file=assert(io.open(core.paths.profile.."/saves/pokeblack.sav","rb"))
  file:seek("set",0x21300)
  local data=file:read(432)
  file:close()
  local function u16(i) return data:byte(i+1)+256*data:byte(i+2) end
  return u16(14),u16(420)+65536*u16(422),data:sub(7,12)
end
local function check(level,wins,marks)
  local black,count=record()
  assert(black==level and count==wins,"unexpected visitor level or clear count")
  swap()
  local _,_,board=record()
  swap()
  assert(board==marks,"unexpected marks on the host's tree")
end
check(1,1,string.char(0,0,2,0,0,0))
local starting=mission.bag(575)
dofile("tests/black/entralink_stash.lua")
dofile("tests/black/entralink_capture.lua")
dofile("tests/black/entralink_item.lua")
dofile("tests/black/entralink_battle.lua")
check(5,5,string.char(2,2,2,2,2,0))
dofile("tests/black/entralink_rescue.lua")
check(12,6,string.rep(string.char(0),6))
assert(mission.bag(575)==starting+27)
print("Six Entralink mission slots cleared, seven Black Levels awarded and host board reset")
