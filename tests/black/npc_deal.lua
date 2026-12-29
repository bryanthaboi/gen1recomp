-- Muted OrbStack guest, continue:npc_deal:npc-driftveil42 or npc-magikarp42.
-- The two checkpoints have the offer available and no pending dialogue.
assert(home:match("^/out/") and os.getenv("BLACK_CONTINUE")=="1")
local Single=require("src.core.game5.native.Single")
local function display()
  T(0,c.BLACK_VIDEO)
  return Single.get(host)
end
local function text()
  T(0,c.BLACK_DETAILS)
  return core:inspect():match("text ([^\n]*)") or ""
end
local function back()
  assert(M(1500,"B",14,free),"still in a conversation")
  F(15)
end
local function answer(row,word)
  if f.choice_count==0 then
    assert(M(920,"A",16,function()return f.choice_count==2 end),"missing choice")
  end
  F(30)
  assert(text():find(word,1,true),text())
  assert(display().index==1 and f.choice_count==2 and f.choice_rows==2)
  Single.choice(host,f,f.choice_x*8+9,8*f.choice_y+(row-0.5)*4*f.choice_h)
  assert(host.choiceTap and host.choiceTap.index==row-1)
  for _=1,45 do
    if not host.choiceTap then break end
    T(Single.choiceKeys(host,f))
  end
  assert(not host.choiceTap)
  F(185)
end
local function partySlot(expected)
  T(0,c.BLACK_DETAILS)
  local slot=assert(core:inspect():match("party 5 ([^\n]*)"))
  assert(slot:find("^"..expected),slot)
end
F(380)
local trade=f.zone==101
local cash=f.money
assert(free() and (trade and f.party==6 or f.zone==263 and f.party==5))
local function talk()
  if trade then
    -- The boy wanders and gets a new object index after reloading.
    for _=1,6 do
      T(0,c.BLACK_INSPECT)
      local boy=assert(core:inspect():match("object (%d+) [^\n]- boy\n"))
      obj(tonumber(boy))
      F(125)
      if not free() then break end
    end
  else
    P("A")
    F(125)
  end
  assert(not free())
end
local offer=trade and "Basculin" or "Magikarp"
talk()
answer(2,offer)
back()
assert(f.money==cash and f.party==(trade and 6 or 5))
if trade then partySlot("572 20 ") end
talk()
answer(1,offer)
if trade then
  assert(f.overlay==91)
  local lcd,x,y,key=Single.map(display().layout,180,120)
  assert(lcd==2 and not key)
  tap(x,y)
  F(196)
  assert(text():find("start the Pokémon trade",1,true))
  P("A")
  local dual=0
  for _=1,42 do
    F(45)
    local v=display()
    if f.overlay==119 then
      assert(f.sub==119 and v.layout.base==0,"missing trade animation")
      for i=1,2 do
        local screen,u,w,action=Single.map(v.layout,128,(i-1)*96+48)
        assert(screen==i and u==128 and w==96 and action=="a")
      end
      dual=dual+1
    elseif dual>0 then break end
  end
  F(170)
  assert(dual>=15 and f.overlay==21 and text():find("my Basculin",1,true))
else
  assert(f.money==cash-500)
  F(218)
  answer(2,"nickname")
  assert(text():find("Returns not accepted",1,true))
end
back()
save()
T(0,c.BLACK_LOAD)
assert(f.save_status==3)
F(390)
assert(free() and f.money==cash-(trade and 0 or 500) and f.party==6)
partySlot(trade and "550 25 75 75 453 498 36 242 15625 20 20 20 15 158 " or "129 5 (%d+) %1 150 0 0 0 ")
talk()
assert(f.choice_count==0 and text():find(trade and "you traded me" or "Returns not accepted",1,true))
back()
print(offer,"decline, acceptance, party, price and one-time offer after reload passed")
