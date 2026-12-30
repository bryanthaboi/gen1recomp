-- Use copies of the Nimbasa and Driftveil saves as for infrared.lua.
local link=require("tests.black.cgear")
local function commands()
  for _=1,210 do
    if f.battle_screen==1 and peer.frame.battle_screen==1
      and f.battle_busy==0 and peer.frame.battle_busy==0 then return end
    link.press(1,"B")
  end
  S("failed")
  error("no commands")
end
link.start()
link.activity(83,56)
F(960)
link.touch(104,70,181)
link.touch(104,145,250)
F(1170)
commands()
S("rotation")
assert(f.battle_rule==3)
link.touch(124,90,42)
assert(f.battle_screen==5)
link.touch(46,173,68)
S("rotated-moves")
link.both(function(i)
  if i==1 then tap(65,49) else tap(195,95) end
  F(64)
end)
commands()
S("rotated",0,c.BLACK_DETAILS)
assert(core:inspect():find("side 2 511 50 ",1,true),"Pansage didn't rotate in")
tap(127,170);F(80)
tap(124,52);F(80)
swap()
tap(124,92);F(50);tap(62,50);F(85)
swap()
link.press(65,"B")
link.depart()
print("C-Gear Rotation Battle, forfeit and two field saves passed")
