-- Play on two copies of field saves with C-Gear. Finish one screen
-- before switching players, just as on a single Mac with the F8 key.
local link=require("tests.black.cgear")
link.start()
link.activity(124,101)
F(1370)
S("feeling")
assert(f.overlay==101 and peer.frame.overlay==101)
link.touch(124,32,400)
S("rhythm")
link.both(function(i)
  for j=1,10 do tap(110+i,90,4,j%2==0 and 11+i or 14) end
  F(275)
end)
F(255)
S("sync")
link.both(function(i)
  -- The second contact on a resistive screen shifts the stylus
  -- toward the middle without a release between contacts.
  for _=1,178 do T(0,0,i==1 and 18 or 24,126+i) end
  for _=1,179 do T(0,0,127,126+i) end
  F(120)
end)
F(670)
S("result")
assert(f.bgm==1320 or f.bgm==1321,"no result music")
link.touch(124,114,200)
S("sweet-heart")
link.touch(124,114,500)
link.touch(199,180,411)
link.depart()
print("C-Gear Feeling Check and two field saves passed")
