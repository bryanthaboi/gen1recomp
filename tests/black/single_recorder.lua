-- Run with play.lua on a private subway-* copy of subway-check-set3.
-- The seventh Single Train battle is already recorded on this save.
assert(home:match("/subway%-") and os.getenv("BLACK_CONTINUE")=="1")
local Single=require("src.core.game5.native.Single")
local ffi=require("ffi")
local function saveBytes()
  local file=assert(io.open(home.."/saves/pokeblack.sav","rb"))
  local bytes=file:read("*a")
  file:close()
  return bytes
end
local before=saveBytes()
local layout
local function advance(frames)
  F(frames)
  T(0,c.BLACK_VIDEO+c.BLACK_DETAILS)
  layout=Single.get(host).layout
end
local function point(x,y)
  local screen,u,v,action=Single.map(layout,x,y)
  assert(screen==2 and not action,("unreachable at %d,%d"):format(x,y))
  return u,v
end
local function touch(x,y,frames)
  tap(point(x,y))
  advance(frames)
end

advance(376)
assert(free() and f.zone==67)
P("X")
advance(54)
touch(45,94,166) -- Bag
touch(11,180,69) -- Key Items
touch(192,24,80)
touch(181,132,260) -- Use Vs. Recorder
assert(f.overlay==187 and layout.base==2)
touch(126,95,252)
touch(102,41,216) -- Battle Videos
touch(102,41,215) -- My Video
assert(layout.base==1 and #layout>0)
-- The card animates. Only compare the label within the Profile button.
local function profileLabel()
  local rows={}
  for y=22,41 do
    rows[#rows+1]=ffi.string(core.bottom+4*(256*y+70),4*116)
  end
  return table.concat(rows)
end
local profile=profileLabel()
touch(64,176,154) -- Profile
assert(profileLabel()~=profile)
touch(64,176,100)
assert(profileLabel()==profile)
touch(151,176,249) -- Play
assert(f.overlay==187 and has(c.BLACK_BATTLE) and layout.base==1)
advance(1070)
local data=core:inspect()
local hp,max=data:match("side 3 532 50 (%d+) (%d+)")
assert(data:find("side 2 245 50 ",1,true) and hp and tonumber(hp)<tonumber(max),
       "recorded Suicune did not damage Timburr")
assert(f.battle_screen==6 and layout.base==0)
for i,x in ipairs({106,166,226}) do
  local u,v=point(x,177)
  assert(u==({38,128,216})[i] and v==(i==2 and 176 or 168))
end
touch(166,177,280) -- Stop
assert(f.overlay==187 and not has(c.BLACK_BATTLE) and layout.base==1)
touch(215,176,145) -- Quit My Video
assert(layout.base==2)
touch(104,150,155) -- Quit Battle Videos
touch(104,150,260) -- Quit recorder
assert(f.overlay==70 and layout.base==2)
assert(before==saveBytes(),"recorder changed the saved game")
print("Vs. Recorder: Suicune vs. Timburr, playback stopped, Bag restored, save unchanged")
