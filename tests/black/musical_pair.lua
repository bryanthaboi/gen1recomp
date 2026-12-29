-- Two independent four-badge Nimbasa copies with the tutorial complete.
-- Start in Nimbasa or at the left counter before joining a group.
-- The left reception counter saves both games before forming a group.
assert(peer and os.getenv("BLACK_CONTINUE")=="1")
assert(home:match("/musical%-") and peer.paths.profile:match("/musical%-"))
local link=require("tests.black.cgear")
local both,touch=link.both,link.touch
local function text()
  T(0,c.BLACK_DETAILS)
  return core:inspect():match("text ([^\n]*)") or ""
end
local function expect(s)
  local t=text()
  assert(t:find(s,1,true),"Expected "..s..", saw "..t)
  print(t)
end
local function advance(n)
  both(function() P("A") end)
  F(n or 94)
end
local function leader(n) P("A");F(n) end
F(355)
both(function()
  assert(free() and f.badges==4)
  if f.zone==62 then
    obj(6,false)
    F(340)
  end
  assert(f.zone==77)
  obj(11)
  F(159)
  expect("friends can perform together")
end)
advance()
advance()
advance()
advance(199)
touch(62,34,92)
touch(197,134,210)
advance()
both(function() P("D") end)
advance()
both(function() expect("Launch DS Wireless") end)
advance(199)
advance(604)
both(function() expect("saved the game") end)
advance(110)
advance()
advance()
-- The first player leads, the second joins.
P("D")
advance(216)
expect("Which show")
leader(269)
swap()
assert(f.radio_parents>0)
P("A")
swap()
F(199)
expect("Add to your group")
leader(146)
expect("group is ready")
leader(99)
expect("Is this group OK")
leader(705)
radio()
link.press(28)
F(157)
assert(f.zone==78 and peer.frame.zone==78)
link.press(24)
F(210)
link.press(11)
F(231)
both(function() assert(f.bgm==1108) end)
local controls=require("tests.black.musical_controls")
local drag,hearts=controls.drag,controls.hearts
both(function() drag(185,110,125,75) end)
both(function() drag(148,126,125,76) end)
-- Put one parasol on each side so we can see both players' Appeals.
both(function(i)
  drag(196,92,i==1 and 144 or 108,74)
end)
touch(127,180,185)
touch(18,172,430)
link.press(3)
F(1460)
both(function(i)
  T(0,c.BLACK_VIDEO)
  assert(f.bgm==1110 and hearts()==3-i)
end)
tap(219,155)
F(350)
swap()
tap(34,160)
swap()
F(490)
both(function()
  T(0,c.BLACK_VIDEO)
  assert(hearts()==0)
end)
for i=1,70 do
  F(100)
  if text():find("display your Musical Photo",1,true) then break end
end
F(145)
both(function() expect("display your Musical Photo") end)
touch(219,60,350)
both(function() expect("Good job!") end)

-- Each player has to advance the owner's comments. Two Trainers may
-- share a name and a review, so count transitions rather than names.
local previous,reviews={},{0,0}
for _=1,260 do
  both(function(i)
    if free() then F(12) return end
    P("B",4,8)
    local t=text()
    if #t>0 and t~=previous[i] then
      if t:find("Dress Up performance",1,true) then reviews[i]=reviews[i]+1 end
      print(i,t)
      previous[i]=t
    end
  end)
  if free() and bit.band(peer.frame.flags,c.BLACK_FREE)~=0 then break end
end
F(80)
radio()
both(function(i)
  assert(reviews[i]==4,"missing Musical results")
  assert(free() and f.zone==77 and f.radio_state==0 and f.radio_dropped==0)
  save()
end)
both(function()
  T(0,c.BLACK_LOAD)
  assert(f.save_status==3)
  F(490)
  assert(free() and f.zone==77)
  T(0,c.BLACK_INSPECT)
  local photo=assert(core:inspect():match("object (%d+) [^\n]- photo\n"))
  obj(tonumber(photo))
  F(119)
  expect("Musical Photo saved")
end)
both(function() P("A") end)
F(156)
both(function(i)
  T(0,c.BLACK_VIDEO)
  assert(f.overlay==112)
  local colors,count={},0
  for p=0,256*192-1,7 do
    local rgb=core.top[p*4]*65536+core.top[p*4+1]*256+core.top[p*4+2]
    if not colors[rgb] then colors[rgb]=true count=count+1 end
  end
  assert(count>50,"empty photo viewer")
  print(i,"photo colors",count)
end)
both(function() P("B") end)
F(245)
both(function() assert(free() and f.zone==77) end)
print("Paired Musical, both Appeals, four reviews and both saved photos passed")
