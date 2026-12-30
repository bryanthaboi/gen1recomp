-- Muted container QA on a disposable eight-badge Opelucid Center save,
-- outside the door with no shortcuts registered (controls-charge25).
assert(os.getenv("BLACK_CONTINUE")=="1")
local Single=require("src.core.game5.native.Single")
local function field()
  assert(M(1500,"B",14,free))
  F(16)
end
local function register(x,y,app)
  P("X");F(62);tap(x,y);F(176)
  assert(f.overlay==app)
  tap(app==68 and 54 or 180,176)
  F(55);field()
end
local function choose(x,y,expected)
  assert(has(c.BLACK_FIELD_CHOICE),"missing choice window")
  print("touch",x,y,"window",f.choice_x,f.choice_y,f.choice_w,f.choice_h,
        "list",f.choice_count,f.choice_rows,f.choice_scroll,f.choice_cursor)
  Single.choice(host,f,x,y)
  if expected==nil then return assert(not host.choiceTap,"outside tap selected an item") end
  assert(host.choiceTap and host.choiceTap.index==expected,"incorrect tap row")
  for _=1,100 do
    assert(host.choiceTap,"menu closed before confirmation")
    local key=Single.choiceKeys(host,f)
    if key==1 then
      assert(f.choice_scroll+f.choice_cursor==expected,"confirmed the wrong row")
      T(1);F(18)
      return
    end
    T(key)
  end
  error("cursor did not reach tapped row")
end
F(380)
assert(free() and f.zone==120 and f.x==425 and f.z==173)
register(179,139,68) -- Options
register(45,94,70)   -- Bag
P("Y");F(62)
assert(has(c.BLACK_FIELD_SHORTCUT) and f.choice_count==2 and f.choice_cursor==0)
choose(55,160)
choose(55,128,1)
F(165)
assert(f.overlay==70,"Y shortcut opened the wrong app")
field()
obj(1,false);F(163)
assert(free() and f.zone==122)
obj(5);F(20);P("A A",5,40);F(146)
assert(f.choice_cursor==0 and f.choice_rows==7)
local money=f.money
choose(45,56)
choose(174,56,2) -- Ultra Ball, not the highlighted Poké Ball
F(90);T(0,c.BLACK_DETAILS)
assert(core:inspect():find("Ultra Ball",1,true),"wrong item prompt")
P("A");F(84)
assert(f.choice_count==2 and f.choice_cursor==0)
choose(216,128,1) -- No
F(96)
assert(f.money==money and f.choice_rows==7,"purchase not declined")
P("D D D D D D D D",4,16)
F(30)
assert(f.choice_scroll>0)
choose(174,24,f.choice_scroll)
print("Registered shortcuts and shop list taps passed")
