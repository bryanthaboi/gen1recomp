-- Drive the title menu through the real viewport and pointer mapping.
local ok,ffi=pcall(require,"ffi")
if not ok then print("Black title controls need LuaJIT") return end
local C=require("src.core.game5.native.Client").bind()
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black single-screen title")
local Game=require("src.core.game5.native.Game")
local view=require("src.core.game4.Preferences")
local f=ffi.new("BlackFrame")
f.root,f.sub,f.overlay,f.flags=88,2,-1,C.BLACK_TITLE_MENU
local game=Game.new()
game.native={frame=f,top=ffi.new("uint8_t[?]",C.BLACK_SCREEN),
  bottom=ffi.new("uint8_t[?]",C.BLACK_SCREEN)}
game.loading,game.dualScreen=false,false
game.input:init(true)

local function menu(rows,cursor,y)
  f.frame=f.frame+1
  for i=0,7 do f.title_rows[i]=rows[i+1] or 8 end
  f.title_cursor,f.title_y=cursor or 0,y or 16
  f.slot_count=rows[1]==0 and 2 or 0
end
local function tap(x,y)
  game.titleTap,game.latch=nil,{}
  local l,t,s=view.viewport(game.dualScreen)
  game:point(1,l+2*s*(x+.5),t+2*s*(y+.5))
  return game.titleTap and game.titleTap.index
end

-- A saved game puts the fourth command partly outside the native LCD
-- and the following commands entirely below it. Each visible target must
-- have room for a line of text, in the order reported by the cartridge.
local function checkRows(rows,label)
  local order,heights,last={},{},nil
  for y=0,191 do
    local index=tap(128,y)
    if index then
      if index~=last then order[#order+1]=f.title_rows[index] end
      heights[index]=(heights[index] or 0)+1
    end
    last=index
  end
  T.same(order,rows,label.." row order")
  for i=0,#rows-1 do
    T.check((heights[i] or 0)>=14,label.." full target for row "..i)
  end
end

local saved={0,1,2,5,6}
menu(saved)
checkRows(saved,"Continue")
tap(12,56)
T.eq(game.latch.left,4,"previous save")
tap(243,56)
T.eq(game.latch.right,4,"next save")
game:keypressed("f7")
T.eq(game:singleIndex(),2,"F7 shows lower LCD")
T.eq(tap(40,84),nil,"lower LCD cannot confirm Continue")
T.eq(game.latch.left,4,"lower LCD save picker")
game:keypressed("f7")
T.eq(game:singleIndex(),1,"F7 returns to menu")

game.dualScreen=true
T.eq(tap(128,127),0,"dual Continue keeps native height")
T.eq(tap(128,128),1,"dual New Game keeps native position")
T.eq(tap(128,176),3,"dual WFC keeps native position")
game.dualScreen=false

local unlocked={0,1,2,3,4,5,6,7}
menu(unlocked)
checkRows(unlocked,"all unlocked")
menu(unlocked,7,152)
checkRows(unlocked,"native cursor scrolled to Relocator")
menu({1,2,5,6})
T.eq(tap(128,15),nil,"no save top margin")
T.eq(tap(128,16),0,"no save starts at New Game")
T.eq(tap(128,40),1,"no save keeps native command spacing")
T.eq(tap(128,112),nil,"no save stops at sentinel")
T.finish()
