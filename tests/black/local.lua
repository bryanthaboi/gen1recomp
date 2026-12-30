-- Two disposable Castelia Center profiles from events.lua (Celebi first,
-- Raikou second). Use BLACK_CONTINUE=1 and BLACK_PARTNER=second-test-name.
-- All communication, including the game's trade save, is local.
assert(peer and os.getenv("BLACK_CONTINUE")=="1")
local function checkParty(species)
  T(0,c.BLACK_DETAILS)
  local received=tonumber(core:inspect():match("party 3 (%d+)"))
  assert(received==species,("expected %d, got %s"):format(species,tostring(received)))
end
local function message()
  T(0,c.BLACK_DETAILS)
  return core:inspect():match("text ([^\n]*)") or ""
end
local function expect(s)
  local t=message()
  if not t:find(s,1,true) then S("unexpected");error("Expected "..s..", saw "..t) end
end
local function walk(name)
  T(0,c.BLACK_INSPECT)
  local id=core:inspect():match("object (%d+) [^\n]- "..name.."\n")
  assert(id,"missing object "..name)
  obj(tonumber(id))
  F(20)
end
local function both(n,k)
  for _=1,n do
    P(k or "A",4,8); swap()
    P(k or "A",4,8); swap()
  end
end
local function sameZone(z)
  radio()
  if f.zone~=z or peer.frame.zone~=z then
    for i=1,2 do
      print("Unexpected zone",i,f.zone,message())
      S("zone-"..i);swap()
    end
  end
  assert(f.zone==z and peer.frame.zone==z)
  assert(f.radio_dropped==0 and peer.frame.radio_dropped==0)
end
F(355)
sameZone(41)
for _,species in ipairs({251,243}) do
  checkParty(species)
  walk("receptionist, Union Room")
  M(1100);F(340)
  assert(f.zone==422 and has(c.BLACK_SPECIAL_MAP))
  T(0,c.BLACK_SAVE)
  assert(f.save_status==-2,"unsafe quick save")
  swap()
end
F(520)
sameZone(422)
walk("HILBERT")
F(320);swap();F(112)
expect("has contacted you")
P("A A A",4,40);F(50)
swap();F(32)
expect("something you wanted to do")
P("A A",4,32);F(50)
P("A");F(175)
swap();F(70)
expect("Trainer Card")
M(166);F(266);S("trainer-card")
swap();F(110)
assert(f.overlay==111 and peer.frame.overlay==111)
P("B");swap();P("B");F(156);swap();F(50)
expect("What would you like to do?")
P("D D A");F(62);swap();F(105)
expect("trade offer")
M(175);swap();M(142);F(258);swap()
for i=1,2 do
  assert(f.overlay==119)
  P("A");F(62)
  tap(141,59);F(40);tap(185,156);F(80)
  if i==1 then swap() end
end
for i=1,2 do
  tap(214,179);F(80);expect("your selection")
  tap(183,61);F(50)
  if i==1 then swap() end
end
F(110)
for _=1,2 do
  expect("one each")
  tap(191,61);F(80);swap()
end
F(120)
for _=1,2 do
  P("A");F(62);tap(71,46);F(50);tap(197,134);F(85)
  swap()
end
F(80)
S("trade")
for _=1,2 do
  expect("Is it OK to trade")
  tap(196,156);F(50);swap()
end
F(170)
both(29);S("trade-transfer");both(46)
require("tests.black.finish_trade")()
checkParty(251);swap();checkParty(243)
for _=1,10 do
  F(130)
  if f.zone==422 and peer.frame.zone==422 then break end
end
sameZone(422)
F(150)
expect("What would you like to do?")
P("D A");F(99)
P("A");F(62);S("rules")
P("D D D A");F(99);swap();F(64)
expect("proposed a battle")
both(13);F(700);swap()
sameZone(150)
go(3,5);F(36);swap()
go(9,5);F(430);swap()
for i=1,2 do
  assert(f.overlay==91,"expected team selection")
  tap(i==1 and 169 or 53,32);F(50);tap(197,134);F(50);tap(210,179);F(65)
  if i==1 then swap() end
end
local function commands()
  return f.battle_screen==1 and peer.frame.battle_screen==1
    and f.battle_busy==0 and peer.frame.battle_busy==0
end
for _=1,160 do if commands() then break end;both(1,"B") end
assert(commands(),"battle command")
S("colosseum")
for turn=1,8 do
  for _=1,2 do
    tap(124,90);F(17);assert(f.battle_screen==2)
    tap(188,56);F(30);swap()
  end
  for _=1,200 do
    if commands() or f.zone==150 and peer.frame.zone==150 then break end
    both(1,"B")
  end
  if not commands() then break end
end
F(240);sameZone(150);S("result")
assert(f.radio_heard>0 and peer.frame.radio_heard>0)
swap();go(6,10);F(80)
expect("Communication will end")
both(23);F(340);sameZone(422)
for _=1,2 do F(34,"D");F(70);M(90);swap() end
both(23);F(340);sameZone(41)
for _,species in ipairs({243,251}) do
  T(0,c.BLACK_LOAD)
  assert(f.save_status==3)
  F(540);checkParty(species)
  swap()
end
sameZone(41)
print("Local Trainer Cards, trade, Single Battle and two cartridge reloads passed")
