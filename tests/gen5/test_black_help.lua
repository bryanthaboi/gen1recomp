local T=require("tests.harness").suite("Black Help System")
local source=os.getenv("BLACK_ROM")
if not source then
  print("Black Help System checks skipped (set BLACK_ROM)")
  T.finish()
  return
end
love=love or require("tests.love_stub")
require("tests.gen5._images")
local Cart=require("src.import.gen5.Cart")
local Game5=require("src.core.Game5")
local Computer=require("src.core.game5.field.Computer")
local Help=require("src.core.game5.menu.Help")
local Mail=require("src.core.game5.menu.Mail")
local file=assert(io.open(source,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()

local g=Game5.new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.opening=nil
g:scene("field")
g.player.name="Hero"
g.say=function() end
local p=g.player
local function press(...) for _,key in ipairs({...}) do g:press(key) for _=1,20 do g:update(1/60) end end end

g:event(function() Mail.pc(g) end)
T.eq(g.field.computer and g.field.computer.clip,2,"the PC's screen lights up")
local rows=g.service.rows
T.eq(rows[#rows-1],"Help","the front menu has the Help System")
for i=2,#rows-1 do press("down") end
press("a")
for _=1,30 do g:update(1/60) end
T.eq(g.service.kind or g.service.step,"front","it opens on its first page")
press("a","a","a")
T.eq(#(p.help or {}),1,"an opened topic is marked as read")
T.eq(Help.valid(p.help),true,"the marks can be saved")
T.eq(Help.valid({256}),false,"a mark past the last bit")
T.eq(Help.valid({3,3}),false,"a mark twice")
press("b","a")
T.eq(#p.help,1,"reading it again adds nothing")
press("b","b","b","start")
for _=1,60 do g:update(1/60) end
T.check(not g.script,"the cross leaves the PC")
T.eq(g.field.computer.clip,3,"and its screen goes dark")

local clips={{frames=16},{frames=15},{frames=16}}
local at=g.field.computer
local function frame(x,y,time)
  local clip,index=Computer.frame(g.field,p,x,y,clips,time)
  return (clip==clips[1] and 1 or clip==clips[2] and 2 or 3)..":"..index
end
T.eq(frame(at.x,at.y-1,at.started+10),"3:15","the last frame stays")
T.eq(frame(at.x+3,at.y,at.started),"1:0","another PC stays dark")
at.clip=2
T.eq(frame(at.x,at.y-1,at.started+16/30+0.001),"2:1","the lit screen repeats")
p.map="zone:1"
T.eq(frame(at.x,at.y,at.started),"1:0","leaving the room resets it")
T.finish()
