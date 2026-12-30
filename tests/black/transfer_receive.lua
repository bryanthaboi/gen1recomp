-- Explicit synthetic local-child fixture for an isolated, unlocked
-- Relocator checkpoint only. Never run this in the player's profile.
local answer=os.getenv("BLACK_TRANSFER_TEST")
assert(answer=="decline" or answer=="accept","select the test response explicitly")
assert(home:match("/transfer%-") and not peer and os.getenv("BLACK_CONTINUE")~="1")
local function saveImage()
  local file=assert(io.open(home.."/saves/pokeblack.sav","rb"))
  local bytes=file:read("*a")
  file:close()
  return bytes
end
local before=saveImage()
local function recruit()
  F(560)
  P("A")
  F(225)
  P("A")
  F(210)
  assert(has(c.BLACK_TITLE_MENU) and f.slot==1)
  local row
  for i=0,7 do if f.title_rows[i]==7 then row=i; break end end
  assert(row,"use a copy with the Relocator unlocked")
  for i=1,row do P("D",4,37) end
  assert(f.title_cursor==row)
  P("A")
  F(260)
  assert(f.root==107)
  P("A")
  F(480)
  assert(f.donor_mode==2 and f.donor_status==1)
  return tonumber(f.donor_space)
end
local space=recruit()
assert(space>0)
local m=r.donor[0]
local fixture=require("src.core.game5.native.Gifts").events[2]
assert(fixture.species==251)
m.species,m.version,m.level=fixture.species,fixture.origin,fixture.level
m.language,m.ot_id,m.pid,m.ball=2,1234,112233,16
for i=0,3 do m.ot[i]=("TEST"):byte(i+1) end
m.moves[0],m.moves[1]=93,105
for i=0,5 do m.ivs[i]=12+i end
local function offer(n)
  r.donor_action,r.donor_count=1,n
  T()
  r.donor_action,r.donor_count=0,0
  T()
  return tonumber(f.donor_status)
end
assert(offer(1)==-4,"ordinary Celebi offered to the Relocator")
F(5)
assert(f.donor_status==1 and f.donor_space==space)
m.fateful=1
r.donor[1]=m
assert(offer(2)==-5,"duplicate records accepted")
F(5)
assert(offer(1)==2,"eligible fixture rejected")
local saved=0
local previous=""
local responded=false
local key=0
for i=1,2400 do
  T(key,c.BLACK_DETAILS)
  key=0
  if f.save_status==4 then break end
  assert(f.donor_status>=0,"unexpected transfer error "..f.donor_status)
  saved=math.max(saved,tonumber(f.donor_saved))
  local info=core:inspect()
  local state=info:match("donor ([^\n]+)")
  if state and state~=previous then
    print(i,state,info:match("text ([^\n]+)") or "")
    previous=state
  end
  if state and state:match("^32 %d+ 2 ") and not responded then
    S("transfer-confirm")
    key=answer=="accept" and "A" or "B"
    responded=true
  elseif i%53==0 and state and (state:match("^32 %d+ 1 ") or responded) then
    key="A"
  end
end
assert(responded and f.save_status==4,"failed to finish the Relocator")
if answer=="decline" then
  assert(saved==0 and before==saveImage(),"rejected offer wrote to the save")
else
  assert(saved==1 and before~=saveImage(),"destination PC or Pokédex verification failed")
  assert(recruit()==space-1,"the received Pokémon did not survive reboot")
  local savedImage=saveImage()
  assert(offer(1)==-5,"a second copy of the same donor was accepted after reboot")
  F(10)
  assert(f.donor_status==1 and f.donor_space==space-1 and saveImage()==savedImage)
end
print("Relocator local-child "..answer.." passed")
