-- Nuvema Town after the credits, Ducklett with Fly in slot 5.
local Single=require("src.core.game5.native.Single")
local function display()
  T(0,c.BLACK_VIDEO)
  assert(f.overlay==225)
  return Single.get(host).layout
end
local function touch(x,y,wait)
  local lcd,sx,sy,action=Single.map(display(),x,y)
  assert(lcd==2 and sx==x and sy==y and not action,"manual control hidden")
  tap(sx,sy)
  F(wait)
end

F(380)
assert(free() and f.zone==389)
P("X"); F(62)
tap(53,38); F(120)
tap(45,114); F(68)
tap(197,106); F(166)
assert(f.overlay==72)
tap(132,91); F(50)
P("A"); F(78)
P("A"); F(498)
assert(f.zone==62)
obj(5,false); F(190)
assert(f.zone==65)
T(0,c.BLACK_INSPECT)
local id=assert(core:inspect():match("object (%d+) [^\n]- PC\n"))
obj(tonumber(id)); F(98)
P("A"); F(132)
P("D D D D",5,23)
assert(f.choice_cursor==4 and f.choice_count==6)
P("A"); F(218)
P("A"); F(156)

touch(105,35,120) -- Categories
touch(84,26,119)  -- Main Menu
touch(81,26,130)  -- Continue
assert(select(4,Single.map(display(),145,180))=="other")
Single.toggle(host)
assert(display().base==1 and select(4,Single.map(display(),128,95))=="other")
Single.toggle(host)
touch(241,179,120)
touch(241,179,120)
touch(241,179,120)
touch(209,178,162)
assert(free() and f.zone==65)
print("PC manual categories, text, illustration, Back and Quit accessible")
