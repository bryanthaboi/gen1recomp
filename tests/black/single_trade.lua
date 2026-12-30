-- Isolated controls-trio18 and surf copies. Offer the fourth party
-- members and cancel at the final prompt, without exchanging saves.
local link=require("tests.black.cgear")
local Single=require("src.core.game5.native.Single")
local function room()
  T(0,c.BLACK_VIDEO+c.BLACK_DETAILS)
  local view=Single.get{native=core}
  assert(f.overlay==119 and view.index==2,"trade controls hidden")
  return view
end
local function target(view,x,y,stroke)
  local screen,u,v,action,p=Single.map(view.layout,x,y,stroke)
  assert(screen==2 and u==x and v==y and not action,"trade tap redirected")
  return p
end
local function touch(x,y,wait)
  link.both(function()
    target(room(),x,y)
    tap(x,y)
  end)
  F(wait)
end
local function swipe(x,step)
  local stroke
  local view=room()
  for _=1,31 do
    stroke=target(view,x,177,stroke)
    T(0,c.BLACK_VIDEO,x,177)
    view=Single.get{native=core}
    assert(f.overlay==119 and view.index==2)
    x=x+step
  end
  F(70)
end
local function grid()
  local view=room()
  local count=0
  for y=24,94,4 do
    for x=100,152,4 do
      if view:pixel(2,x,y)<165 then count=count+1 end
    end
  end
  return count
end
local function cards(view)
  local _,_,_,action=Single.map(view.layout,80,90)
  assert(action=="other","missing offer cards")
  local game={native=core}
  Single.toggle(game)
  assert(Single.get(game).index==1)
  Single.toggle(game)
  assert(Single.get(game).index==2)
end

link.start()
link.both(function(i)
  T(0,c.BLACK_DETAILS)
  local species=i==1 and 640 or 551
  assert(core:inspect():find("party 3 "..species.." ",1,true),"wrong trade pair")
end)
link.activity(170,54)
for _=1,220 do
  if f.overlay==119 and peer.frame.overlay==119 then break end
  F(24)
end
assert(f.overlay==119 and peer.frame.overlay==119,"missing trade room")
F(1140)
link.both(function() room();P("A");F(62) end)
local party=grid()
swipe(178,-3)
assert(grid()<party/2,"PC box did not open")
swipe(88,3)
assert(grid()>party/2,"swipe did not return to the party")
touch(141,59,80)
touch(185,156,150)
link.both(function() cards(room()) end)
touch(191,155,150)
link.both(function(i)
  local view=room()
  assert(core:inspect():find(i==1 and "Trade Virizion" or "Trade Sandile",1,true))
  cards(view)
  target(view,42,18)   -- question
  target(view,196,133) -- Trade
  target(view,191,155) -- Summary
end)
touch(191,178,240)
link.both(function()
  room()
  assert(core:inspect():find("trade has been canceled",1,true))
end)
link.press(1,"B")
F(105)
touch(239,180,118)
link.both(function()
  target(room(),184,88) -- No
  assert(core:inspect():find("trade will be ended",1,true))
end)
touch(184,60,780)
link.both(function() assert(free() and f.radio_dropped==0) end)
print("Single-screen IR party, PC, offer cards, confirmation and exit passed")
