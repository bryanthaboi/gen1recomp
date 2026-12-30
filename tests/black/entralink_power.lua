-- A solo copy of the visiting player's save from entralink.lua.
-- The game remembers that the C-Gear was on when the player saved.
assert(not peer and home:match("/entralink%-") and os.getenv("BLACK_CONTINUE")=="1")
local function expect(s)
  T(0,c.BLACK_DETAILS)
  local t=core:inspect():match("text ([^\n]*)") or ""
  if not t:find(s,1,true) then S("unexpected");error("Expected "..s..", saw "..t) end
end
for n=1,3 do
  F(555)
  assert(free() and f.zone==62)
  tap(105,170)
  F(119)
  tap(141,179)
  F(119)
  S("balance-"..(6-n*2))
  tap(155,179)
  F(119)
  if n<3 then
    expect("Exp. Point Power")
    P("A")
    F(99)
    expect("receive more Exp. Points")
    P("A")
    F(99)
    tap(141,179)
    F(80)
    S("active-"..n)
    tap(220,179)
    F(80)
    tap(236,179)
    F(125)
    save()
    T(0,c.BLACK_LOAD)
    assert(f.save_status==3)
  else
    -- With no orbs left the center button is Check instead of Yes.
    expect("Checking the status of Pass Power")
  end
end
print("Solo Exp. Point Power activation twice across reloads and depleted-orb guard passed")
