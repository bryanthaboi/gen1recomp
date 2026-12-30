-- Use BLACK_CONTINUE=1 with a *copy* of a test .sav in the QA profile,
-- standing in front of a trainer who accepts a challenge with A. For the
-- same save in melonDS see scripts/heartgold-orb/black_continue.py.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(355)
assert(free(),"expected to continue into the field")
S("continued")
if os.getenv("BLACK_CHALLENGE")=="1" then
  -- Normal comparisons need only the two endpoints. Request a transition
  -- trace explicitly when investigating animation or timing.
  local trace=os.getenv("BLACK_TRACE_TRANSITIONS")=="1"
  local start=f.frame
  local last=0
  for i=1,5200 do
    if f.battle_screen==1 and f.battle_busy==0 then break end
    local key=i%16<=3 and "A" or 0
    if trace and i%12==0 then S(("trainer-%04d"):format(i),key)
    else T(key) end
    if last~=f.message then
      last=f.message
      print("message",f.frame-start)
      D("^text")
    end
  end
  assert(f.battle_screen==1,"did not reach battle command selection")
  F(35)
  S("command")
  D("^side")
  print("frames to command",f.frame-start-37)
  -- The two idle sprites have independent animation cycles. Search long
  -- enough to see the same combination as the captured cartridge frame.
  require("tests.black.compare")(tonumber(os.getenv("BLACK_PHASES")) or 1300,"command")
else
  P("X")
  F(85)
  S("menu")
end
