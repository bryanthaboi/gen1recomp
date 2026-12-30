-- Android touch layout, pause and file boundaries using only in-memory files.
love=require("tests.love_stub")
love.system.getOS=function() return "Android" end
local T=require("tests.harness").suite("Black Android")
local Game=require("src.core.Game5")
local pad=require("src.core.TouchControls")
local view=require("src.core.game4.Preferences")
local fs=love.filesystem
local game=Game.new()
game.text={get=function(_,_,i) return "T"..i end}
game.menu,game.audio,game.player={},{effect=function() end,pause=function() end},{}
game.input:init(true)
game.touchControls=pad
pad:init()
pad:applyOptions(view.touchControls(game.host,5))
T.check(pad.shoulders and pad.generation==5,"Black shoulder layout")
local function touch(x,y)
  local l,t,s,across,down=view.viewport(game.dualScreen)
  if game.dualScreen and y>=192 then l,t=l+across*s,t+down*s-384*s end
  local px,py=l+2*s*(x+.25),t+2*s*(y+.25)
  game:touchpressed(1,px,py)
  game:touchreleased(1,px,py)
end
function game:event() self.chosen=self.cursor end
for _,size in ipairs({{360,800},{800,360}}) do
  love.graphics.getDimensions=function() return size[1],size[2] end
  for _,dual in ipairs({false,true}) do
    game.dualScreen=dual
    game:fitPad()
    local l,t,s,across,down=view.viewport(dual)
    if dual then
      T.same({pad.clearX,pad.clearY,pad.clearW,pad.clearH},{l+across*s,t+down*s,512*s,384*s},"reserve touch LCD")
    else
      T.eq(pad.clearX,nil,"single LCD releases reserved area")
    end
    local layout=pad:layout()
    for _,button in ipairs(pad:buttons()) do
      local zone=layout[button]
      if pad:shown(button) then
        T.check(zone.cx>=0 and zone.cy>=0 and zone.cx<size[1] and zone.cy<size[2],"visible "..button)
        if dual then
          T.check(not view.touch(zone.cx,zone.cy,true),"touch LCD clear of "..button)
        end
      end
    end
    game.mode,game.hasFile,game.continue,game.chosen="titlesave",true,{},nil
    touch(128,56)
    T.eq(game.chosen,1,"Continue on upper display")
    touch(128,dual and 130 or 106)
    T.eq(game.chosen,2,"New Game below Continue")
    if dual then
      game.chosen=nil
      touch(128,192+56)
      T.eq(game.chosen,nil,"lower display cannot load a save")
    else
      local a=layout.a
      game:touchpressed(2,a.cx,a.cy)
      game:touchpressed(3,a.cx,a.cy)
      game:touchreleased(2,a.cx,a.cy)
      T.check(game.input:isTouchDown("a"),"other finger holds A")
      game:focus(false)
      T.check(not game.input:isTouchDown("a") and not next(pad.touches),"interrupted touch released")
      game:onResume()
    end
  end
end
game.mode="menu"
game.menu.recomp=require("src.core.game5.Recomp").new(game)
touch(216,192+180)
T.eq(game.menu.recomp,nil,"Back closes settings")
local calls=0
local function picker() calls=calls+1 end
love.system.pickFile,love.system.createFile=picker,picker
fs.write("picked_save.sav","private")
fs.write("pending_export.sav","previous")
local dropped={open=picker,read=picker,getSize=picker}
local ok,why=game:importSave(dropped)
T.check(not ok and why=="unsupported","decline raw save")
ok,why=game:keypressed("f3")
T.check(not ok and why=="this game has no save to export yet","F3 reports the empty Black slot")
game:keypressed("f3",true)
T.eq(calls,0,"no system picker or file access")
T.eq(fs.read("picked_save.sav"),"private","existing pick intact")
T.eq(fs.read("pending_export.sav"),"previous","existing export intact")
T.finish()
