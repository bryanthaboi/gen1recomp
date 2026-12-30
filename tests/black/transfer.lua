-- Run tests/black/play.lua on an isolated copy of a save whose scientist
-- has already unlocked the Relocator. Start on the title, not Continue.
-- The default test never requests an eligible Pokémon or an item.
assert(os.getenv("BLACK_CONTINUE")~="1" and not peer)
local function image()
  local file=assert(io.open(home.."/saves/pokeblack.sav","rb"))
  local bytes=file:read("*a")
  file:close()
  return bytes
end
local before=image()
local function text()
  T(0,c.BLACK_DETAILS)
  local s=core:inspect()
  print(s:match("text ([^\n]*)"))
  return s
end
F(560)
P("A")
F(225)
P("A")
F(210)
assert(has(c.BLACK_TITLE_MENU) and f.slot==1,"expected the isolated slot-1 title menu")
local row
for i=0,7 do if f.title_rows[i]==7 then row=i; break end end
assert(row,"unlock Relocator with the scientist and save in-game first")
for i=1,row do P("D",4,37) end
assert(f.title_cursor==row)
S("relocator-row")
P("A")
F(260)
assert(f.root==107)
S("relocator-confirm")
P("A")
F(480)
assert(text():find("Relocator ID",1,true))
S("relocator-waiting")
P("B")
F(180)
assert(text():find("cancel the Relocator",1,true))
S("relocator-cancel")
P("B")
F(190)
assert(text():find("Relocator ID",1,true))
if c.BLACK_PROTOCOL>=0x424B0007 then
  assert(f.donor_mode==2 and f.donor_status==1)
  local space=f.donor_space
  local function submit(count)
    r.donor_action,r.donor_count=1,count
    T()
    r.donor_action,r.donor_count=0,0
    T() -- The game consumes input at the next VBlank.
    return f.donor_status
  end
  for _,case in ipairs({{7,-1},{1,-4}}) do
    assert(submit(case[1])==case[2],"malformed donor request was not rejected")
    F(8)
    assert(f.donor_status==1 and f.donor_space==space and f.donor_saved==0)
  end
  if os.getenv("BLACK_TRANSFER_EMPTY")=="1" then
    assert(submit(0)==2)
    F(300)
    assert(f.donor_saved==0 and f.donor_mode==2)
    S("relocator-empty")
    text()
    for i=1,1300 do
      T(i%45<4 and "A" or 0)
      assert(f.donor_saved==0)
      if f.save_status==4 then break end
    end
    assert(f.save_status==4 and image()==before,"empty transfer changed the save or failed to exit")
    print("Relocator empty donor and unchanged save passed")
    return
  end
end
P("B")
F(180)
for i=1,400 do
  T(i<=3 and "A" or 0)
  if f.save_status==4 then break end
end
assert(f.save_status==4,"Relocator did not reset to title")
assert(before==image(),"cancel changed the destination save")
print("Relocator recruitment, cancel, resume, title reset and unchanged save passed")
