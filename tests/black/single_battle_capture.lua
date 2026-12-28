-- Use BLACK_CONTINUE=1 with a disposable copy of the Route 4 checkpoint.
-- Find a wild encounter in the sand, try the six Great Balls in the Bag
-- and decline the nickname by touching the second half of the new row.
local ui=require("tests.black.single_battle_view")
local Single=require("src.core.game5.native.Single")
local function command()
  return f.battle_screen==1 and f.battle_busy==0
end
assert(os.getenv("BLACK_CONTINUE")=="1")
F(355)
assert(free() and f.zone==326,"expected Route 4")
go(422,563)
for i=1,80 do
  if not free() then break end
  go(422,i%2==0 and 563 or 560)
end
assert(M(2200,0,16,command) and f.battle_wild==1,"expected wild encounter")
for n=1,6 do
  F(25)
  ui.touch(ui.capture("wild"..n,1),104,176,80)
  ui.touch(ui.capture("bag"..n,197),195,38)
  ui.touch(ui.capture("balls"..n,197),47,30)
  ui.touch(ui.capture("ball"..n,197),121,175,70)
  ui.capture("throw"..n,0)
  -- The Pokédex registration notice waits for input before overlay 92.
  assert(M(3600,"A",90,function()return command() or f.overlay==92 end),
         "capture did not return to commands or start registration")
  if not command() then break end
end
assert(f.overlay==92,"no successful catch in six throws")
local start=f.frame
for i=1,1800 do
  T(0,c.BLACK_VIDEO)
  local layout=Single.get(host).layout
  if #layout>0 then break end
  if i%90==0 and not has(c.BLACK_BATTLE) then P("A") end
end
F(18)
local prompt=ui.capture("nickname",0)
assert(#prompt>0 and core:inspect():find("nickname",1,true))
local yes,_,a=ui.point(prompt,60,120)
local no,_,b=ui.point(prompt,196,120)
assert(yes==2 and no==2 and a==56 and b==104)
ui.touch(prompt,196,120)
assert(M(1200,"B",20,free) and f.party==4,"nickname choice did not return to the field")
print("Capture and nickname prompt passed",f.frame-start)
