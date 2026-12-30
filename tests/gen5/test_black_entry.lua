-- LuaJIT, BLACK_ROM. Entering Pokémon for the Battle Subway.
love=require("tests.love_stub")
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then return T.finish("Black entry (skipped)") end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Entry=require("src.core.game5.menu.Entry")
local Subway=require("src.core.game5.activities.Subway")
local battle=require("src.core.game5.Battle").new(cart)
local text=require("src.core.game5.Text").new(cart)
local p=require("src.core.game5.Profile").new()
for i,own in ipairs({{495,17},{506,17},{511},{495},{150},{519}}) do
  p.party[i]=battle.data:mon(own[1],20)
  p.party[i].item=own[2]
end
local g={player=p,cart=cart,battle=battle,text=text,audio={effect=function() end}}
local co,done,chosen
function g:resume(answer)
  local ok,slots=coroutine.resume(co,answer)
  assert(ok,slots)
  if coroutine.status(co)=="dead" then done,chosen=true,slots end
end
local function open(count)
  done,chosen=false,nil
  co=coroutine.create(function() return Subway.pick(g,count) end)
  g:resume()
end
local function press(keys) for key in keys:gmatch("%a+") do Entry.press(g,key) end end
local function saying(id,label)
  T.eq(g.service.message,id,label)
  press("a")
  T.eq(g.service.message,nil,"the message closes")
end

open(3)
press("a a")
T.eq(g.service.order[1],1,"the first one enters")
press("right a a")
saying(145,"the same item")
press("down a a")
saying(144,"the same species")
press("left left")
T.eq(g.service.index,2,"left goes back one place at a time")
press("right a a down")
T.eq(g.service.index,5,"down stays in the column")
press("a")
press("down down")
T.eq(g.service.menu,1,"a banned one has two choices")
press("b down a")
T.eq(g.service.message,89,"three are needed")
press("a up up a a")
T.eq(#g.service.order,1,"NO ENTRY takes one out")
press("a a down down a")
T.eq(g.service.message,89,"still three")
press("a right right a a")
T.eq(g.service.index,1,"past CANCEL to the first")
press("a a left left left a a")
T.eq(g.service.index,7,"the last one leads to CONFIRM")
p.party[2].item=nil
press("right right right a a")
saying(95,"no more than three")
press("left left left a")
T.check(done and #chosen==3,"confirmed")
T.check(Subway.team(battle.data,p,67,chosen)~=nil,"the team is accepted")

open(2)
press("a a b")
T.check(done and chosen==nil,"B cancels")
open(2)
Entry.tap(g,20,20)
T.eq(g.service.menu,1,"touching a Pokémon opens its choices")
Entry.tap(g,200,130)
Entry.tap(g,20,70)
Entry.tap(g,200,130)
Entry.tap(g,120,180)
T.check(done and chosen[1]==1 and chosen[2]==3,"by touch alone")
T.finish("Black entry")
