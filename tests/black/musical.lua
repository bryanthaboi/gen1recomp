-- Four-badge Nimbasa save with Pignite leading, initial Prop Case,
-- dressing tutorial complete. Use a fresh copy for each BLACK_SHOW.
assert(not peer and home:match("/musical%-") and os.getenv("BLACK_CONTINUE")=="1")
local show=tonumber(os.getenv("BLACK_SHOW") or 1)
assert(show>=1 and show<=4 and show%1==0)
local function text()
  T(0,c.BLACK_DETAILS)
  return core:inspect():match("text ([^\n]*)") or ""
end
local function expect(s)
  local t=text()
  if not t:find(s,1,true) then S("unexpected");error("Expected "..s..", saw "..t) end
  print(t)
end
local controls=require("tests.black.musical_controls")
local drag,hearts=controls.drag,controls.hearts
-- The carousel can settle a few pixels apart. Locate the cane's long
-- vertical stroke on the rendered screen before dragging the handle.
local function cane()
  for x=155,218 do
    local length=0
    for y=48,150 do
      local p=(y*256+x)*4
      if core.bottom[p]==20 and core.bottom[p+1]==20 and core.bottom[p+2]==20 then
        length=length+1
        if length==29 then return x-1,y-8 end
      else length=0 end
    end
  end
  error("Cane missing from carousel")
end

F(355)
assert(free() and f.zone==62 and f.badges==4)
obj(6,false)
F(340)
assert(f.zone==77)
obj(1)
F(119)
P("A A A",4,90)
P("A",4,175)
tap(62,34)
F(80)
tap(197,134)
F(210)
for i=2,show do P("D") end
S("shows")
P("A A",4,90)
F(375)
assert(f.zone==78)
M(720)
F(238)
S("undressed")
assert(f.bgm==1108)
-- Move the carousel, then place the parasol, hat, cane and belt.
drag(185,110,125,75)
-- Release the glasses outside the body to reveal the next group of props.
for i=-6,25 do
  local t=math.max(0,i)/25
  T(0,0,148-23*t,126-50*t)
end
T(0,0,0,0)
F(50)
drag(192,96,144,74)
drag(201,88,108,74)
drag(197,89,124,59)
drag(163,121,108,74)
S("cane")
local x,y=cane()
drag(x,y,108,74)
S("dressed")
tap(127,180)
F(183)
S("ready")
tap(18,172)
F(340)
assert(f.zone==78)
P("A")
F(620)
assert(f.bgm==1109)
F(843)
S("appeals")
assert(f.bgm==1109+show)
assert(hearts()==3,"Missing handheld props")
tap(34,160)
F(727)
S("first-appeal")
assert(hearts()==2,"First appeal did not consume the left prop")
tap(219,155)
F(166)
S("both-appeals")
assert(hearts()==0,"Second appeal did not consume the right prop")
for i=1,130 do
  F(100)
  if text():find("display your Musical Photo",1,true) then break end
end
expect("display your Musical Photo")
F(145)
S("photo")
tap(219,60)
F(266)
expect("Good job!")
assert(M(3200,"B",14,free))
F(95)
assert(f.zone==77)
S("fans")
T(0,c.BLACK_INSPECT)
local fan
for id,x,z in core:inspect():gmatch("object (%d+) %d+ (%d+) (%d+) ") do
  if tonumber(z)==14 and math.abs(tonumber(x)-14)<=3 then fan=tonumber(id) end
end
if fan then
  obj(fan)
  F(139)
  local greeting=text()
  print(greeting)
  assert(M(1200,"B",14,free))
  F(15)
  -- Some fans only comment on the performance.
  if greeting:find("Prop",1,true) then expect("Prop Case") end
end
save()
T(0,c.BLACK_LOAD)
assert(f.save_status==3)
F(490)
T(0,c.BLACK_INSPECT)
local photo=assert(core:inspect():match("object (%d+) [^\n]- photo\n"))
obj(tonumber(photo))
F(119)
expect("Musical Photo saved")
P("A")
F(156)
S("photo-reloaded")
assert(f.overlay==112)
print("Musical",show,"two appeals and saved photo passed")
