-- Use BLACK_CONTINUE=1 on a private pre-encounter Friday checkpoint
-- facing the basement Musharna. Leave the game at its first command.
F(380)
assert(free() and f.zone==153 and f.x==11 and f.z==3,"expected Dreamyard basement")
T(0,c.BLACK_INSPECT)
assert(core:inspect():find(" Musharna\n",1,true),"weekly encounter absent")
P("A")
assert(M(2400,"A",16,function()
  return f.battle_screen==1 and f.battle_busy==0
end),"Musharna did not engage")
T(0,c.BLACK_DETAILS)
assert(f.battle_wild==1 and core:inspect():find("side 3 518 50 ",1,true),
  "expected a wild level 50 Musharna")
print("Dreamyard Friday encounter reached the first command")
