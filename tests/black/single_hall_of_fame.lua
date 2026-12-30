-- Use play.lua on a private hof-* copy of the post-Alder hall-of-fame save.
-- Visit both PC records without saving, swapping Pokémon or replaying a battle.
assert(home:match("/hof%-") and os.getenv("BLACK_CONTINUE")=="1")
local ffi=require("ffi")
local Single=require("src.core.game5.native.Single")
local function warp(id,zone)
  obj(id,false)
  F(520)
  assert(free() and f.zone==zone)
end
local function view(frames)
  F(frames)
  T(0,c.BLACK_VIDEO)
  return Single.get(host).layout
end
local function touch(layout,x,y,frames)
  local lcd,u,v,action=Single.map(layout,x,y)
  assert(lcd==2 and not action,("unreachable at %d,%d"):format(x,y))
  tap(u,v)
  return view(frames)
end
local function nameAndLevel()
  return ffi.string(core.top+4*256*56,4*256*16)
end

F(376)
assert(free() and f.zone==391 and f.party==5)
warp(0,390)
warp(0,389)
P("X")
F(62)
tap(53,38)
F(120)
tap(173,66) -- Ducklett, fourth in the party
F(68)
tap(197,82) -- Fly
F(166)
assert(f.overlay==72)
tap(132,91)
F(50)
P("A")
F(78)
P("A")
F(448)
assert(free() and f.zone==62)
warp(5,65)
obj(11) -- Nimbasa Pokémon Center PC
F(108)
P("A")
F(76)
assert(f.choice_count==6)
P("D D D A") -- Records
F(96)
P("A")
F(75)
assert(f.choice_count==3)

P("A") -- First game clear
local first=view(215)
assert(f.overlay==171 and first.base==2)
local reshiram=touch(first,128,133,158)
assert(reshiram.base==1 and #reshiram>0)
local firstName=nameAndLevel()
first=touch(reshiram,244,180,118)
assert(first.base==2)
touch(first,244,180,282)
assert(f.choice_count==3 and f.choice_cursor==0)

P("D A") -- Hall of Fame, record 1
local hall=view(215)
assert(f.overlay==171 and hall.base==2)
local emboar=touch(hall,128,133,158)
assert(emboar.base==1 and #emboar>0)
local champion=nameAndLevel()
assert(firstName~=champion)
local kyurem=touch(emboar,172,57,185) -- choose another member in the team inset
assert(kyurem.base==1 and nameAndLevel()~=champion)
hall=touch(kyurem,244,180,118)
assert(hall.base==2)
touch(hall,212,180,311) -- red X exits directly
assert(free() and f.zone==65)
print("PC First game clear and Hall of Fame, member selection, Back and Exit passed")
