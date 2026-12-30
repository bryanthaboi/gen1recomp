-- Use a guest copy of move-family. The trainer faces the Move Reminder
-- with two Heart Scales and an empty fourth move slot on Emboar.
assert(home:match("^/out/") and os.getenv("BLACK_CONTINUE")=="1")
local Single=require("src.core.game5.native.Single")
local function display()
  T(0,c.BLACK_VIDEO)
  return Single.get(host)
end
local function text()
  D("^text")
  return core:inspect():match("text ([^\n]*)") or ""
end
local function touch(x,y,wait)
  local lcd,u,v,action=Single.map(display().layout,x,y)
  assert(lcd==2 and not action and x==u and y==v,"native control obscured")
  tap(u,v,4,wait or 80)
end
local function info(x,y,lcd)
  assert(select(4,Single.map(display().layout,x,y))=="other")
  Single.toggle(host)
  assert(Single.get(host).index==lcd)
end
local function fieldPrompt()
  F(45)
  for _=1,16 do
    if free() or f.overlay~=21 or f.choice_count>0 then break end
    P("A",5,40)
  end
  F(95)
end
local function answer(row)
  assert(display().index==1 and f.choice_count==2 and f.choice_rows==2)
  Single.choice(host,f,f.choice_x*8+9,8*f.choice_y+(row-0.5)*4*f.choice_h)
  assert(host.choiceTap and host.choiceTap.index==row-1)
  for _=1,45 do
    if not host.choiceTap then break end
    T(Single.choiceKeys(host,f))
  end
  assert(not host.choiceTap)
  F(76)
end
local function selectLead()
  answer(1)
  fieldPrompt()
  assert(f.overlay==91,"party")
  touch(48,24,164)
  fieldPrompt()
  F(75)
end
local function rememberedList()
  P("A")
  fieldPrompt()
  assert(text():find("Should a move be remembered",1,true))
  selectLead()
  assert(f.overlay==173 and f.sub==1)
end
local function message()
  for _=1,8 do
    if f.overlay~=173 or f.sub~=2 then break end
    touch(120,165,120)
  end
end
local function question(word)
  message()
  assert(f.overlay==173 and f.sub==4 and text():find(word,1,true),word)
end
local function finish()
  message()
  assert(f.overlay==21)
  assert(free() or M(900,"B",15,free))
  F(18)
end
local function lead()
  T(0,c.BLACK_DETAILS)
  local row=assert(core:inspect():match("party 0 ([^\n]+)"))
  local values={}
  for v in row:gmatch("%d+") do values[#values+1]=tonumber(v) end
  assert(values[1]==500 and values[5]==488 and values[6]==292 and values[7]==535)
  return values[8],values[13]
end
local function scales()
  local file=assert(io.open(home.."/saves/pokeblack.sav","rb"))
  -- The Items pocket starts at 0x18400 in the English Black save.
  file:seek("set",0x18400)
  local pocket=file:read(4*310)
  file:close()
  for p=1,#pocket,4 do
    local a,b,cnt,hi=pocket:byte(p,p+3)
    if a==0 and b==0 then break end
    if a==93 and b==0 then return cnt+hi*256 end
  end
  return 0
end
local function persist(id,points,cost)
  local move,pp=lead()
  assert(move==id and pp==points,("got move %d PP %d"):format(move,pp))
  save()
  T(0,c.BLACK_LOAD)
  assert(f.save_status==3)
  F(380)
  assert(free() and f.zone==112 and scales()==cost,"inventory after reload")
  move,pp=lead()
  assert(move==id and pp==points,"wrong move after reload")
  print("After reload",move,"PP",pp,"scales",cost)
end
F(380)
assert(free() and f.zone==112 and f.x==4 and f.z==4 and scales()==2 and lead()==0)
rememberedList()
info(92,181,1)
info(141,88,2)
-- The left of Quit formerly opened Teach, and the left of Teach did
-- nothing. Exercise both strips while the actual two buttons are open.
touch(110,79,45)
touch(187,181,96)
question("Give up")
touch(201,105)
touch(110,79,45)
touch(110,181,111)
question("Hammer Arm")
touch(203,80,141)
finish()
assert(text():find("one Heart Scale"))
persist(359,10,1)

rememberedList()
touch(110,79,46)
touch(144,180,118)
question("Delete an existing move")
touch(203,80,230)
assert(f.overlay==131)
touch(56,125,72)
touch(64,175,219)
question("forget the move Hammer Arm")
touch(203,80,115)
finish()
assert(text():find("one Heart Scale"))
persist(33,35,0)
P("A")
fieldPrompt()
assert(free() and text():find("bring me a Heart Scale"))

local function forget()
  T(0,c.BLACK_INSPECT)
  local id=assert(core:inspect():match("object (%d+) 2 7 4 "))
  obj(tonumber(id))
  fieldPrompt()
  assert(text():find("forget some moves"))
  selectLead()
  assert(f.overlay==131)
  touch(48,124,80)
  fieldPrompt()
  assert(text():find("The move Tackle"))
end
forget()
answer(2)
finish()
assert(lead()==33,"declining deleted a move")
forget()
answer(1)
finish()
assert(text():find("forgotten the move Tackle"))
persist(0,0,0)
print("Move Reminder, replacement, payment, refusal and Move Deleter passed")
