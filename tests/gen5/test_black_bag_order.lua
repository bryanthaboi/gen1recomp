-- Sorting and moving items in the Bag, overlay 70 0x021b7394 and 0x021b7f54.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Bag order skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Bag=require("src.core.game5.Bag")
local Inventory=require("src.core.game5.Inventory")
local Profile=require("src.core.game5.Profile")

local p=Profile.new()
p.name,p.stage="Metro",5
for _,id in ipairs({23,18,26,619,420,150,149}) do T.check(Inventory.add(p,id),"item "..id) end
local g={player=p,cart=cart,time=0,bagPocket=1}
g.audio={effect=function(_,id) g.effect=id end}
function g:press(key) return Bag.press(self,key) end
local function order(pocket)
  local out={}
  for _,id in ipairs(Inventory.list(cart,p)) do
    if Inventory.info(cart,id).pocket==pocket then out[#out+1]=id end
  end
  return table.concat(out,",")
end
T.eq(order(1),"23,18,26","new items go to the end")
T.eq(order(2),"619,420","HMs come after the TMs")
T.eq(order(3),"149,150","Berries keep their numbers")
g.items=Inventory.list(cart,p)
g.cursor=1
g:press("select")
g:press("down")
g:press("a")
T.eq(order(1),"18,23,26","SELECT moves an item")
g:press("select")
g:press("down")
g:press("b")
T.eq(order(1),"18,23,26","B puts it back")
T.eq(g.items[2],23,"on the screen as well")
g:press("start")
T.eq(order(1),"26,23,18","START sorts the pocket")
T.eq(g.effect,0x663,"sort sound")
g:press("a")
T.check(not g.bagSorted,"A closes the message")
T.check(Inventory.remove(p,26) and Inventory.add(p,26),"one more")
T.eq(order(1),"23,18,26","an item that was gone goes to the end")

-- The key flashes, then both screens darken before the field is back.
local lit={}
g.time=5
g.dualScreen=true
local co=coroutine.wrap(function() Bag.leave(g) return "left" end)
T.eq(co(),nil,"the Bag waits for its fade")
local Scenes=require("src.core.game5.Scenes")
for _,tick in ipairs({0,19,22,26}) do
  g.time=5+tick/60
  lit[#lit+1]=select(2,Scenes.brightness(g))
end
T.check(lit[1]==0 and lit[2]==0 and lit[3]>0 and lit[3]<1 and lit[4]==1,"dark from the 20th tick to the 26th")
T.eq(co(),"left","and closes")
T.finish("Black Bag order")
