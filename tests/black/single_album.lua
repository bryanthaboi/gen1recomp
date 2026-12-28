-- Offline copy with an already collected Wonder Card in the first slot.
-- No downloads, card management, or writes. Start with BLACK_CONTINUE=1.
local Single=require("src.core.game5.native.Single")
local keys={up="U",down="D",left="L",right="R",l="LB",r="RB",a="A",b="B"}
local function display()
  T(0,c.BLACK_VIDEO)
  assert(f.root==121)
  return Single.get(host).layout
end
local function control(x,y,expected,wait)
  local layout=display()
  local action=select(4,Single.map(layout,x,y))
  assert(action==expected,("expected %s at (%d,%d), got %s"):format(expected,x,y,tostring(action)))
  if action=="other" then Single.toggle(host)
  else P(assert(keys[action]),4,wait) end
end

F(380)
assert(free())
for i=1,680 do
  T(i<=45 and "LB RB Start Select" or 0)
  if f.save_status==4 then break end
end
F(540)
for _=1,90 do
  if has(c.BLACK_TITLE_MENU) then break end
  P("A",4,24)
end
assert(has(c.BLACK_TITLE_MENU))
P("D D",4,29)
assert(f.title_rows[f.title_cursor]==2)
P("A"); F(300)
control(110,52,"down",62)
control(110,52,"a",347)
assert(display().base==1)
control(172,47,"right",36)
assert(select(4,Single.map(display(),172,47))=="none") -- Empty slot
control(172,119,"down",36)
control(58,119,"left",36)
control(58,47,"up",36)
control(235,16,"r",93)
control(17,16,"l",93)
control(175,15,"other") -- View
assert(display().base==2)
local lcd,x,y,action=Single.map(display(),103,121)
assert(lcd==2 and x==103 and y==121 and not action)
tap(x,y); F(80) -- Native card animation
control(140,24,"other") -- Back to grid
assert(display().base==1)
control(68,45,"other") -- Tapping the selected card also opens View
control(141,23,"other")
control(200,165,"b",268)
control(112,82,"down",62)
control(112,82,"a",260) -- Info
control(112,25,"a",300)
for _=1,4 do control(80,164,"a",300) end
control(64,116,"up",64)
control(64,116,"a",280) -- Back
control(64,116,"down",64)
control(64,116,"a",416) -- Quit
assert(f.root~=121)
print("Card Album selection, paging, details, animation, Info and Quit accessible")
