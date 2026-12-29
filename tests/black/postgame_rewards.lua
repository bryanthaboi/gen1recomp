-- Use BLACK_CONTINUE=1 on one of two disposable post-reward checkpoints.
-- The villa copy stands beside the boy after the full six-trainer run. The
-- Black City copy faces the boss after ten wins and one daily rematch.
-- This only checks the persisted responses, never starts a new battle.
F(380)
assert(free() and (f.zone==414 or f.zone==5))
local villa=f.zone==414
assert(f.x==(villa and 18 or 9) and f.z==(villa and 14 or 5))
local cash=f.money
local seen={}
if villa then P("U",4,15) end
P("A")
for step=1,16 do
  F(45)
  assert(not has(c.BLACK_BATTLE),"unexpected rematch")
  T(0,c.BLACK_DETAILS)
  local message=core:inspect():match("text ([^\n]*)")
  if message then seen[message]=true end
  if free() then break end
  P("B",4,24)
end
assert(free() and f.money==cash,"repeated reward or stuck conversation")
local intro,count=false,false
for line in pairs(seen) do
  if villa then
    if line:find("giving you a little credit",1,true) then count=true end
  else
    if line:find("defeating 20",1,true) then intro=true end
    if line:find("defeated 11",1,true) then count=true end
  end
end
assert(count and (villa or intro),"missing post-reward dialogue")
print(villa and "Riches family challenge complete" or "Black City 11/20 confirmed",cash)
