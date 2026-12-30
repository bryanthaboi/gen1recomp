-- Muted offline BLACK_CONTINUE=1 copy. No microphone or host audio.
local Single=require("src.core.game5.native.Single")
local function title()
  for _=1,90 do
    if has(c.BLACK_TITLE_MENU) then return end
    P("A",4,24)
  end
  error("did not return to the title menu")
end
local function open()
  for _=1,10 do
    if f.title_rows[f.title_cursor]==6 then break end
    P("D",4,29)
  end
  assert(has(c.BLACK_TITLE_MENU) and f.title_rows[f.title_cursor]==6)
  P("A")
  F(350) -- MICTEST_StepRecord ignores exits until 181 updates.
  T(0,c.BLACK_VIDEO)
  assert(f.root==168 and f.overlay==-1)
  assert(r.mic_count==0 and has(c.BLACK_MIC_ACTIVE),"silent sampling did not start")
  local view=Single.get(host)
  assert(view.layout.base==1 and Single.map(view.layout,128,100)==1)
  return view
end

F(380)
assert(free())
for i=1,680 do
  T(i<=45 and "LB RB Start Select" or 0)
  if f.save_status==4 then break end
end
F(540)
title()
local view=open()
-- Each ink pixel in the original four-line message must survive the
-- three-line layout exactly once. Tapping the text cannot cancel.
local copied={}
for y=135,190 do
  for x=2,173 do
    local screen,u,v,action=Single.map(view.layout,x,y)
    assert(screen==2 and action=="none")
    local i=v*256+u
    copied[i]=(copied[i] or 0)+1
  end
end
local count=0
for y=46,111 do
  for x=36,224 do
    if view:pixel(2,x,y)<230 then
      assert(copied[y*256+x]==1,"missing or duplicated Mic Test text")
      count=count+1
    end
  end
end
assert(count>1500)
local screen,x,y,action=Single.map(view.layout,216,172)
assert(screen==2 and x==216 and y==172 and not action)
tap(x,y)
F(140)
assert(f.root==88 and not has(c.BLACK_MIC_ACTIVE),"Mic Test touch exit failed")
title()
open()
P("B")
F(140)
assert(f.root==88 and not has(c.BLACK_MIC_ACTIVE),"Mic Test B exit failed")
title()
print("Mic Test upper animation, instructions, native touch and B mapped",count)
