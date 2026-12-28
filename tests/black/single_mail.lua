-- Use play.lua on a private mail-* copy of the post-Alder hall-of-fame save.
-- Buy Greet Mail, fill the three sentences and signature, then give it to
-- Pansage. The test stops in the field without saving.
assert(home:match("/mail%-") and os.getenv("BLACK_CONTINUE")=="1")
local Single=require("src.core.game5.native.Single")
local layout
local function view(frames)
  F(frames)
  T(0,c.BLACK_VIDEO+c.BLACK_DETAILS)
  layout=Single.get(host).layout
end
local function press(x,y,frames)
  local lcd,u,v,action=Single.map(layout,x,y)
  assert(lcd==2 and not action,("unreachable at %d,%d"):format(x,y))
  tap(u,v)
  view(frames)
end
local function warp(id,zone)
  obj(id,false)
  F(520)
  assert(free() and f.zone==zone)
end

F(376)
assert(free() and f.zone==391 and f.party==5)
warp(0,390)
warp(0,389)
P("X")
F(62)
tap(53,38)
F(120)
tap(173,66) -- Ducklett
F(68)
tap(197,82) -- Fly
F(166)
assert(f.overlay==72)
tap(232,137)
F(50)
P("A")
F(78)
P("A")
F(448)
assert(free() and f.zone==397)
warp(0,398)
local money=f.money
obj(1) -- second clerk at Accumula's Pokémon Center
F(100)
P("A A",5,52)
F(159)
P("A")
F(78)
P("A",4,64)
T(0,c.BLACK_DETAILS)
assert(core:inspect():find("Greet Mail",1,true))
P("A A A",5,62)
F(90)
assert(M(1500,"B",14,free) and money-f.money==50)
F(15)

P("X")
F(42)
tap(45,94)
F(166)
P("U")
view(63)
assert(f.overlay==70)
press(190,24,80)
press(205,132,165) -- Give
assert(f.overlay==91)
press(185,27,217) -- Pansage

local function stationery()
  assert(layout.base==2 and #layout==0,"missing stationery")
end
local function sentence(y)
  stationery()
  press(95,y,170)
  assert(layout.base==2 and layout[1].screen==1 and layout[1].y==32)
end
local function fill(x,y,cx,cy,abc)
  press(x,y,90) -- editable blank
  assert(layout[1].screen==1 and layout[1].y==144)
  if abc then
    press(17,179,90) -- switch to alphabet
    assert(layout[2].screen==2)
    press(17,182,90) -- return to group
    assert(layout[1].y==144)
  end
  press(cx,cy,110)
  assert(layout[2].screen==2 and layout[2].dy==44)
  local lcd,u,v,_,stroke=Single.map(layout,244,79)
  local _,_,drag=Single.map(layout,244,145,stroke)
  assert(lcd==2 and u==244 and drag>v+70,"unmapped scrollbar")
  press(56,62,110) -- first full word on screen
  assert(layout[1].y==32)
end
sentence(43)
fill(92,32,125,112)
press(216,157,150)
sentence(73)
fill(92,16,44,63,true)
fill(79,32,125,110)
press(216,157,150)
sentence(117)
fill(95,16,207,87)
press(216,157,150)
sentence(159) -- single-word signature
fill(125,22,125,110)
press(216,157,150)
stationery()
press(207,157,150)
assert(f.overlay==91 and core:inspect():find("Pansage was given the Greet Mail",1,true))
assert(M(900,"B",14,free))
T(0,c.BLACK_DETAILS)
local party=assert(core:inspect():match("party 1 ([^\n]+)"))
local values={}
for n in party:gmatch("%-?%d+") do values[#values+1]=tonumber(n) end
assert(values[1]==511 and values[14]==137)
print("Greet Mail, Easy Chat group/list/ABC, single-word signature and delivery passed")
