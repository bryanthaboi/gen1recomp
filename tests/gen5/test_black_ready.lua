-- The Ready button, overlay 21 0x021c4f7c and overlay 10 0x0215ff34.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Ready button skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Ready=require("src.core.game5.menu.Ready")
local Apps=require("src.core.game5.Apps")
local Bag=require("src.core.game5.Bag")
local Menu=require("src.core.game5.Menu")
local Options=require("src.core.game5.Options")
local Profile=require("src.core.game5.Profile")
local Inventory=require("src.core.game5.Inventory")
local Serializer=require("src.core.SaveSerializer")
local field=require("src.core.game5.Field").new(cart)
local battle=require("src.core.game5.Battle").new(cart)
local text=require("src.core.game5.Text").new(cart)

local p=Profile.new()
p.name,p.stage,p.starter,p.townMap="Metro",5,498,true
p.party={battle:mon(498,20)}
p.potions=2
p.inventory={[450]=1,[465]=1}
p.map,p.x,p.y,p.dir="town",782,750,"down"
local g={player=p,field=field,battle=battle,text=text,cart=cart,time=0,effects={},opened={}}
g.audio={effect=function(_,id) g.effects[#g.effects+1]=id end}
function g:say(line) self.line=line end
function g:music(id) self.song=id end
function g:event(fn,...)
  self.script,self.mode=coroutine.create(fn),"field"
  assert(coroutine.resume(self.script,self,...))
  if coroutine.status(self.script)=="dead" then self.script=nil end
end
function g:resume(value)
  assert(coroutine.resume(self.script,value))
  if coroutine.status(self.script)=="dead" then self.script,self.mode=nil,"field" end
end
function g:press(key) if self.mode=="bag" or self.mode=="dex" then return Apps.press(self,key) end end
local function switchPage() end
local function useMenu(_,choice)
  g.opened[#g.opened+1]=choice
  if choice==2 then return Apps.open(g,choice,switchPage) end
end

for item,id in pairs(Ready.items) do
  T.eq(text:get(173,id):match("}([^{]+){"):gsub("%W",""),(text:get(54,item):gsub("%W","")),"list name of item "..item)
end
T.check(text:get(173,Ready.options)=="Options","list name of the options")

-- The Bag, the options and the card each set their own entry.
g.dualScreen=true
g:event(function() Apps.open(g,2,switchPage) end)
for i,id in ipairs(g.items) do
  g.cursor=i
  if id==450 then Bag.press(g,"down") g.cursor=i g:press("y") end
end
T.eq(table.concat(p.ready,","),"0","Y in the Bag sets the Bicycle")
for i,id in ipairs(g.items) do if id==17 then g.cursor=i end end
g:press("y")
T.eq(table.concat(p.ready,","),"0,"..(10+Inventory.info(cart,17).pocket),"Y in another pocket sets its page")
g:press("y")
for i,id in ipairs(g.items) do if id==442 then g.cursor=i end end
local _,row=nil,1
for i,id in ipairs(g.items) do
  if id==442 then break end
  if Inventory.info(cart,id).pocket==4 then row=row+1 end
end
Bag.tap(g,126,24*row)
T.eq(table.concat(p.ready,","),"0,1","tapping an item's box sets it")
Bag.tap(g,180,180)
T.eq(table.concat(p.ready,","),"0,1,14","the footer's box sets the Key Items page")
g:press("start")

local options=Options.new(cart)
options:begin(p)
options:press("y")
local menu=Menu.new(cart)
menu:begin(p,true)
menu.game,menu.card=g,true
menu:press("y")
T.eq(table.concat(p.ready,","),"0,1,14,24,21","the options and the card join the end of the list")

T.check(Profile.valid(p,field,battle),"the list can be saved")
local back=Serializer.decode(Serializer.encode(p))
T.eq(table.concat(back.ready,","),"0,1,14,24,21","the list keeps its order in a save")
for name,bad in pairs({twice={0,0},high={25},gap={[1]=0,[3]=1},empty={},text={"0"}}) do
  back.ready=bad
  T.check(not Profile.valid(back,field,battle),"a damaged list is refused: "..name)
end

-- The list opens with two or more entries.
local function open() g:event(Ready.open,useMenu,switchPage) end
open()
local s=g.service
T.check(s and s.screen==Ready,"the list opens")
Ready.press(g,"up")
T.eq(s.index..","..s.top,"5,0","up from the first row wraps to the last")
Ready.press(g,"select")
Ready.press(g,"down")
Ready.press(g,"down")
T.eq(s.line,0,"the line wraps to the top")
Ready.press(g,"a")
T.eq(table.concat(p.ready,",").." "..s.index,"21,0,1,14,24 1","the entry moves to the line")
Ready.press(g,"select")
Ready.press(g,"down")
Ready.press(g,"down")
Ready.press(g,"a")
T.eq(table.concat(p.ready,",").." "..s.index,"0,21,1,14,24 2","an entry moves down")
Ready.press(g,"select")
Ready.press(g,"b")
T.check(g.service==s and not s.line,"B leaves the line first")
s.index=5
Ready.press(g,"a")
T.eq(g.opened[1],5,"A opens the options")
open()
Ready.press(g,"b")
T.check(not g.service and #g.opened==1,"B closes the list")
p.ready={0,1,2,10,11,14,15}
open()
s=g.service
for _=1,4 do Ready.press(g,"down") end
T.eq(s.top,1,"the list scrolls before its last row")
Ready.press(g,"down") Ready.press(g,"down")
T.eq(s.top,2,"the list stops at its end")
Ready.press(g,"down")
T.eq(s.index..","..s.top,"1,0","down from the last row wraps to the first")
Ready.press(g,"b")

-- One entry is used at once.
p.ready={0}
open()
T.check(p.cycling and not g.service,"the only entry is used at once")
p.ready={14}
open()
T.eq(Inventory.info(cart,g.items[g.cursor]).pocket,4,"a page of the Bag opens there")
g:press("start")
Ready.toggle(p,14)
T.eq(p.ready,nil,"an empty list leaves the save")
g.mode=nil
open()
T.eq(g.mode,"field","nothing happens with an empty list")
T.finish("Black Ready button")
