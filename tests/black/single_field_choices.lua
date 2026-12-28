-- Muted container QA on a disposable copy of controls-charge25.
-- In the same Pokémon Center, move off the default row in both types
-- of field prompt. Neither selection should launch the default action.
assert(os.getenv("BLACK_CONTINUE")=="1")
local Single=require("src.core.game5.native.Single")
local function chooseLast(id,yesno)
  obj(id)
  local function ready() return has(c.BLACK_FIELD_CHOICE) end
  assert(ready() or M(480,"A",24,ready),"missing field prompt")
  F(24)
  T(0,c.BLACK_VIDEO)
  local v=Single.get(host)
  assert(ready() and v.index==1 and f.overlay==21)
  assert(f.choice_cursor==0 and f.choice_scroll==0 and f.choice_count==f.choice_rows)
  if yesno then
    assert(f.choice_count==2 and f.choice_x==24 and f.choice_y==10)
  else
    assert(f.choice_count>=3)
  end
  local row=f.choice_count-1
  local x=8*f.choice_x+4*f.choice_w
  local y=8*(f.choice_y+f.choice_h)-8
  local screen,sx,sy,action=Single.map(v.layout,x,y)
  assert(screen==1 and not action)
  Single.choice(host,f,0,sy)
  assert(not host.choiceTap,"outside tap confirmed the default row")
  Single.choice(host,f,sx,sy)
  assert(host.choiceTap and host.choiceTap.index==row)
  for _=1,100 do
    local key=Single.choiceKeys(host,f)
    if key==1 then
      assert(f.choice_cursor==row,"confirmed the wrong row")
      T(key)
      F(16)
      assert(not ready(),"prompt still active")
      assert(free() or M(420,"B",20,free),"did not return to the field")
      F(16)
      return
    end
    assert(host.choiceTap,"prompt closed early")
    T(key)
  end
  error("cursor did not reach the requested row")
end
F(380)
assert(free() and f.zone==120 and f.x==425 and f.z==173)
obj(1,false)
F(163)
assert(free() and f.zone==122)
chooseLast(10,false) -- PC, Log Off
chooseLast(4,true)   -- nurse, No
print("Field list and Yes/No taps passed")
