-- BLACK_CONTINUE=1 on a disposable copy of prebadge8. Follow the actual
-- touch rectangles back to the game, including each relocated button.
local ui=require("tests.black.single_battle_view")
local capture,point,touch=ui.capture,ui.point,ui.touch

assert(os.getenv("BLACK_CONTINUE")=="1")
F(355)
assert(free() and f.zone==121,"expected Opelucid Gym")
assert(M(3600,"A",16,function()return f.battle_screen==1 and f.battle_busy==0 end))
F(40)
local cmd=capture("command",1)
assert(point(cmd,30,127)==1)
P("D",4,28)
P("R",4,28)
-- The last A during the intro can reveal the cursor one frame early.
-- In that case Down moved to Bag and the first Right landed on Run.
if f.battle_cursor==3 then P("R",4,28) end
local cursor=capture("keyboard",1)
assert(cursor~=cmd and f.battle_cursor==2,"missing Pokémon cursor")
touch(cursor,220,176,85)
local party=capture("party",198)
touch(party,174,32)
touch(capture("actions",198),46,171,70)
touch(capture("summary",198),144,171)
capture("details",198)
for _=1,4 do
  if f.battle_screen==1 then break end
  tap(237,174,5,60)
end
touch(capture("command2",1),128,144)
local moves=capture("moves",2)
for i=0,3 do
  local lcd,x,y=point(moves,62+i%2*128,144+math.floor(i/2)*32)
  assert(lcd==2 and x==62+i%2*128 and y==56+math.floor(i/2)*48)
end
touch(moves,241,14)
touch(capture("command3",1),42,176,85)
touch(capture("bag",197),195,38)
touch(capture("balls",197),47,30)
touch(capture("ball",197),123,176,90)
capture("throw",0)
assert(M(500,0,16,function()
  T(0,c.BLACK_DETAILS)
  return core:inspect():find("Trainer blocked",1,true)
end))
capture("blocked",0)
assert(M(3000,0,16,function()return f.battle_screen==1 and f.battle_busy==0 end))
F(42)
touch(capture("command4",1),128,176,60)
capture("run",0)
assert(core:inspect():find("running from a Trainer",1,true))
print("Single-screen battle commands, move slots, party, Bag and throw passed")
