-- Isolated Relocator checkpoint only. The receiver's own confirmation,
-- save and rejection of duplicates are checked in transfer_receive.lua.
return function(game)
  local source=assert(os.getenv("POKEPORT_DRIVER"))
  local ui=assert(loadfile((source:gsub("[^/]+$","black_host.lua"))))()(game)
  local f,press,touch=ui.frame,ui.press,ui.touch
  local fixture=assert(loadfile((source:gsub("drivers/[^/]+$","black/donor_fixture.lua"))))()
  local Binary=require("src.import.gen5.Binary")
  local curve=game.cart:member("a/0/1/6",251):byte(22)
  local xp=Binary.reader(game.cart:member("a/0/1/7",curve)).u32(200)
  local bytes=fixture.box(251,112233,true,93,7,xp)
  local function drop()
    local closed=false
    love.filedropped({
      getSize=function() return #bytes end,
      getFilename=function() return "fixture.pk4" end,
      open=function(_,mode) assert(mode=="r") return true end,
      read=function(_,size) assert(size==#bytes) return bytes end,
      close=function() closed=true end,
    })
    local donor=assert(game.donor,game.hint)
    assert(closed and #donor.rows==1,donor.message)
    assert(donor.rows[1].level==50 and donor.rows[1].species==251)
  end
  ui.title()
  if game.dualScreen then press("f6") end
  local row
  for i=0,7 do if f.title_rows[i]==7 then row=i break end end
  assert(row,"use a checkpoint with the Relocator unlocked")
  for i=1,row do press("down",37) end
  assert(f.title_cursor==row)
  press("z",260)
  assert(f.root==107)
  local C=require("src.core.game5.native.Client").bind()
  local function connect(yes)
    assert(game:singleIndex()==1 and require("bit").band(f.flags,C.BLACK_FIELD_CHOICE)~=0)
    assert(f.choice_rows==2)
    touch(220,yes and 112 or 128,true,yes and 480 or 190)
  end
  connect(true)
  assert(f.donor_mode==2 and f.donor_status==1)
  press("x",190)
  connect(false)
  assert(f.donor_status==1)
  press("f4")
  assert(game.donor and not game.donor.lab,game.hint)
  local pause=f.frame
  drop()
  drop()
  ui.snap("relocator-list")
  touch(100,36)
  touch(40,180)
  assert(#game.donor.selected==1 and game.donor.phase=="confirm" and not game.donor.yes)
  ui.snap("relocator-prompt")
  press("x")
  assert(game.donor.phase=="choose" and f.frame==pause)
  press("x")
  assert(not game.donor and f.donor_status==1 and f.frame>pause)
  press("f5")
  press("tab")
  assert(game.menu.recomp:top().view[1].id=="localDonor")
  press("z")
  assert(not game.menu.recomp and game.donor)
  drop()
  press("z")
  touch(40,180)
  assert(game.donor.phase=="confirm" and not game.donor.yes)
  press("left")
  press("z",6)
  assert(not game.donor and not game.donorFrames and f.donor_status==2,game.hint)
  local req=game.native.input
  assert(req.donor_count==0 and req.donor_action==0 and req.donor[0].species==0)
  print("Relocator file drop, deduplication, cancel, F5 and explicit submission passed")
end
