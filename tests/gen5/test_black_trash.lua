-- LuaJIT, BLACK_ROM. Throwing items away from the Bag.
love=require("tests.love_stub")
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then return T.finish("Black trash (skipped)") end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Apps=require("src.core.game5.Apps")
local Bag=require("src.core.game5.Bag")
local Trash=require("src.core.game5.menu.Trash")
local Letter=require("src.core.game5.menu.Letter")
local battle=require("src.core.game5.Battle").new(cart)
local p=require("src.core.game5.Profile").new()
p.balls,p.inventory=12,{[137]=3,[50]=1,[328]=1,[450]=1}
p.party={battle.data:mon(495,20)}
local g={player=p,cart=cart,battle=battle,text=require("src.core.game5.Text").new(cart),
  audio={effect=function() end},dualScreen=true,time=0}
local co
function g:resume(answer)
  local ok,err=coroutine.resume(co,answer)
  assert(ok,err)
end
function g:press(key) Apps.press(self,key) end
local function open()
  co=coroutine.create(function() Apps.open(g,2,function() end) end)
  g:resume()
end
local function press(keys) for key in keys:gmatch("%a+") do g:press(key) end end
local function seek(id)
  for i,item in ipairs(g.items) do if item==id then g.cursor=i return end end
  error("item "..id.." isn't in the Bag")
end
local function amounts(keys)
  local out={}
  for key in keys:gmatch("%a+") do
    g:press(key)
    out[#out+1]=g.service.n
  end
  return table.concat(out," ")
end

for id,want in pairs({[4]=true,[137]=true,[50]=true,[328]=false,[450]=false}) do
  T.eq(Trash.allowed(g,id),want,"throwing away item "..id)
end

open()
seek(328)
press("a up")
T.eq(g.bagDetail,"cancel","a TM has USE and CANCEL")
press("b")
seek(4)
press("a")
T.eq(g.bagDetail,"give","a ball has no USE here")
press("down a")
T.eq(g.mode,"services","the amount is asked")
T.check(g.service.text:find("Poké Balls",1,true),"by the name of more than one")
T.eq(amounts("right right left left left left down up"),"11 1 12 2 12 2 1 2","the amount goes round")
press("b")
T.eq(g.mode..p.balls,"bag12","B keeps them all")
press("a down a a down a")
T.eq(g.mode..p.balls,"bag12","NO keeps them all")
press("a down a up a")
T.check(g.service.text:find("2 Poké Balls",1,true),"two are about to go")
press("a a")
T.eq(p.balls,10,"two are gone")
T.eq(g.items[g.cursor],4,"the Bag is open at the same item")

seek(50)
press("a")
T.eq(g.bagDetail,"use","a Rare Candy has a use")
press("down down a")
T.eq(amounts("up"),"1","one stays one")
press("a")
T.check(g.service.text:find("1 Rare Candy",1,true),"by the name of one")
press("a a")
T.eq(p.inventory[50],nil,"the last one is gone")
T.eq(g.items[g.cursor],nil,"nothing is left")
T.eq(g.bagPocket,1,"still in the same pocket")
press("right right right right")
T.eq(require("src.core.game5.Inventory").info(cart,g.items[g.cursor]).pocket,0,"right goes round the pockets")
press("a down a")
T.eq(g.mode,"services","the next pocket works")
press("b")

local read,given
Letter.read=function() read=true end
Letter.compose=function() given=true end
seek(137)
press("a a")
T.check(read and g.mode=="bag","CHECK shows the paper and comes back")
press("a")
T.eq(g.bagDetail,"check","Mail starts with CHECK")
Bag.tap(g,200,155)
T.eq(g.mode,"services","TRASH by touch")
Trash.tap(g,240,130)
Trash.tap(g,180,110)
Trash.tap(g,220,60)
Trash.tap(g,100,100)
T.eq(p.inventory[137],nil,"all three letters are gone")

p.inventory[137]=1
press("b")
open()
seek(137)
press("a down a")
T.eq(g.mode,"party","GIVE asks who takes it")
g:resume(1)
T.check(given,"and writes the letter")

g.dualScreen=false
open()
seek(4)
press("select a a a")
T.eq(p.balls,9,"Select on a single screen")
seek(450)
press("select")
T.eq(g.mode,"bag","Key Items stay")
T.finish("Black trash")
