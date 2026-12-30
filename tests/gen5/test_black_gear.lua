-- The C-Gear's shape, power button and part positions.
local T=require("tests.harness")
local Gear=require("src.core.game5.menu.Gear")
local asked,answer={},true
local g={player={cgear=true,trainerId=13},battle={msg=function(_,bank,id) return bank..":"..id end}}
function g:event(fn) fn() end
function g:ask(line) asked[#asked+1]=line return answer end
for i=1,5 do
  T.check(Gear.tap(g,128,22),"the logo takes the tap")
  T.eq(g.player.cgearShape,i%5,"the logo steps through five shapes")
end
T.check(Gear.on(g.player),"the C-Gear starts on")
Gear.tap(g,222,170)
T.eq(g.player.cgearActive,false,"the power button turns it off")
Gear.tap(g,222,170)
T.eq(g.player.cgearActive,true,"the power button turns it back on")
answer=false
Gear.tap(g,222,170)
T.eq(g.player.cgearActive,true,"NO leaves it on")
T.eq(table.concat(asked," "),"22:2 22:0 22:2","the original's questions")
T.check(not Gear.tap(g,128,100),"the rest of the screen is left alone")
local x,y=Gear.place(4,1)
T.eq(x..","..y,"112,80","even columns sit half a part lower")
T.finish("black C-Gear")
