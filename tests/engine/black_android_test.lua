-- Android file picker and geometry with in-memory files and no JVM.
local ok,ffi=pcall(require,"ffi")
if not ok then print("Black Android controls need LuaJIT") return end
local Client=require("src.core.game5.native.Client")
local C=Client.bind()
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black Android")
local Game=require("src.core.game5.native.Game")
local pad=require("src.core.TouchControls")
local view=require("src.core.game4.Preferences")
local fs=love.filesystem
T.check(not Game.new().android,"desktop unchanged")
love.system.getOS=function() return "Android" end
local function noop() end
local f=ffi.new("BlackFrame")
f.flags,f.gift_status,f.frame=C.BLACK_TITLE_MENU,-100,1
f.slot_count,f.slot,f.root,f.overlay=2,2,88,88
f.title_rows[0],f.title_rows[1],f.title_rows[2]=0,1,255
local game=Game.new()
game.native={frame=f,input=ffi.new("BlackInput"),importPath=Client.importPath,
  top=ffi.new("uint8_t[?]",256*192*4),bottom=ffi.new("uint8_t[?]",256*192*4),
  send=function() return true end}
game.audio={queue=noop,pause=noop,effect=noop}
game.host=require("src.core.SaveData").defaultOptions()
game.field.zoom,game.speedOverride,game.scripted=1,1,true
game:received()
game.input:init(true)
game.touchControls=pad
pad:init()
pad.active,pad.enabled,pad.shoulders,pad.img=true,true,true,{}
local function touch(x,y)
  game:touchpressed(1,x,y)
  game:touchreleased(1,x,y)
end
local function toolbar(x)
  local v=game.androidView
  touch(v.bx+x*v.bar,v.by+12*v.bar)
end
local function lcd(x,y)
  local v=game.androidView
  local l,t,s=view.viewport(game.dualScreen)
  touch(v.x+v.k*(l+2*s*x),v.y+v.k*(t+2*s*y))
end
for _,size in ipairs({{360,800},{800,360}}) do
  love.graphics.getDimensions=function() return size[1],size[2] end
  for _,dual in ipairs({false,true}) do
    game.dualScreen=dual
    game:fitPad()
    local v=game.androidView
    T.check(v.bar>0 and v.by>=0,"toolbar clear of LCD")
    for _,button in ipairs(pad:buttons()) do
      T.check(pad:shown(button),"visible "..button)
    end
    lcd(70,118)
    T.eq(game.titleTap and game.titleTap.index,1,"native title row")
    game:clearInput()
    lcd(10,dual and 282 or 40)
    T.eq(game.latch.left,4,"slot previous")
    game:clearInput()
  end
end
local picks=0
love.system.pickFile=function(kind)
  T.eq(kind,"sav","save picker")
  picks=picks+1
  return true
end
local picked="picked_save.sav"
fs.write(picked,"stale")
toolbar(42)
toolbar(42)
T.eq(picks,1,"no duplicate picker")
T.check(not fs.getInfo(picked),"discard stale result")
fs.write("pick_error.flag","cancelled:"..picked)
game:update(1/60)
T.check(not game.androidFile and not game.request,"picker cancelled")
toolbar(42)
fs.write(picked,"bad")
game:update(1/60)
T.check(not game.androidFile and not game.request and not fs.getInfo(picked),"reject wrong size")
local data=string.rep("A",524288)
toolbar(42)
fs.write(picked,data)
game:update(1/60)
T.eq(ffi.string(game.native.input.save_path),fs.getSaveDirectory().."/"..picked,"native import")
T.check(fs.getInfo(picked) and game.androidFile.phase=="import","staging retained until reply")
f.transfer=-2
game:received()
T.check(not game.androidFile and not fs.getInfo(picked),"clear stage on native rejection")
T.eq(game.hint,"This save is from another game.","keep core validation")
local name="Pokemon Black - Slot 2"
local dir="saves/black/full/saves/exports/"
fs.write(dir..name..".sav","old")
local exported
love.system.createFile=function(file,dest)
  T.eq(dest,fs.getSaveDirectory(),"private destination")
  T.eq(file,name.." (2).sav","newly created export")
  exported=fs.read("pending_export.sav")
  return true
end
toolbar(128)
T.eq(game.request,C.BLACK_EXPORT,"request validated export")
game:submit(false,false)
fs.write(dir..name.." (2).sav",data)
f.transfer=2
game:received()
T.check(exported==data and fs.read(dir..name..".sav")=="old","unchanged old export")
fs.write("export_done.flag","ok")
game:update(1/60)
T.check(not game.androidFile and not fs.getInfo("pending_export.sav"),"export complete")
toolbar(220)
T.check(game.menu.recomp,"settings button")
game:keypressed("escape",false,"acback")
T.check(not game.menu.recomp,"Back closes settings")
game:keypressed("escape",true,"acback")
T.check(not game.menu.recomp,"Back repeat ignored")
game:keypressed("appback")
T.check(game.menu.recomp,"Back opens settings")
game:keypressed("appback")
f.flags=C.BLACK_IN_GAME+C.BLACK_WRITING
game:syncMode()
game:keypressed("escape",false,"acback")
T.check(not game.menu.recomp and not game.leaving,"writing protected")
T.finish()
