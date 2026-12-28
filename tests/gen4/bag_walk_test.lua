-- The ways through the Bag: the grid, the tabs, pages, what it remembers, and
-- what it says. HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/bag_walk_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold ways through the Bag")
local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=require("tests.gen4.support.screens").love()
require("src.core.Input"):init()
local Bag=require("src.core.game4.Bag")
local Dialogue=require("src.core.game4.Dialogue")
local FieldMenu=require("src.core.game4.FieldMenu")
local Inventory=require("src.core.game4.Inventory")
local Mart=require("src.core.game4.Mart")
local Party=require("src.core.game4.Party")
local Roster=require("src.core.game4.battle.Roster")
local text=Dialogue.new(cart)
local eq,check=T.eq,T.check

local function player(items)
  local p={name="Ethan",sprite=0,trainerId=1,map=33,x=1,z=1,flags={},settings={2,1,0},box={},seen={},caught={},inventory={},
    money=1000,party={{species=155,level=20,moves={33}},{species=16,level=10,moves={33}}}}
  Roster.prepare(cart,p)
  for _,row in ipairs(items or {}) do Inventory.add(p,row[1],row[2] or 1) end
  return p
end
local function gameOf(p,dual)
  local log={}
  return {cart=cart,player=p,dialogue=text,dualScreen=dual,screen=function() end,log=log,
    audio={effect=function(_,id) log[#log+1]=id end,cry=function() end}}
end
local function open(game,pocket)
  local bag=Bag.new(cart,game.player,function() game.closed=true end)
  bag.game,bag.audio=game,game.audio
  bag:recall()
  if pocket then bag:select(pocket) end
  return bag
end
local function keys(screen,...) for _,key in ipairs({...}) do screen:keypressed(key) end end
-- From one place to the next: a slot, a tab or CANCEL.
local function walk(bag,steps)
  for _,step in ipairs(steps) do
    bag:keypressed(step[1])
    local at=bag.at and (bag.at=="cancel" and "cancel" or "tab "..bag.at) or bag.selection
    eq(at,step[2],"from there "..step[1])
  end
end

-- ------- the grid
local many={}
for id=17,31 do many[#many+1]={id} end
do
  local p=player(many)
  local bag=open(gameOf(p,true),2)
  eq(#bag.items,15,"fifteen medicines on three pages")
  walk(bag,{{"right",2},{"down",4},{"down",6},{"down","cancel"},{"up",6},{"left",5},{"down","tab 2"},
    {"up",5},{"up",3},{"up",1},{"up","tab 2"},{"left","tab 1"},{"left","tab 8"},{"down",2},{"up","tab 2"},{"down",1}})
  eq(bag.pocket,2,"the cursor alone opens no pocket")
  walk(bag,{{"left",13},{"right",14},{"right",2},{"right",8},{"down",10},{"left",9},{"left",3}})
  walk(bag,{{"left",15},{"down",17}})
  keys(bag,"z")
  check(not bag.actions,"A does nothing where nothing is")
  eq(bag:descriptionLines(),"","and nothing is said about it")
  bag:keypressed("up") bag:keypressed("up") bag:keypressed("up")
  eq(bag.at,2,"on the tab of the open pocket")
  bag:keypressed("right")
  eq(bag:descriptionLines(),bag.labels[3],"the upper screen tells about the tab it points at")
  keys(bag,"z")
  eq(bag.pocket,3,"A opens it")
  eq(bag.at,3,"and stays there")
  keys(bag,"r")
  eq(bag.pocket..":"..bag.at,"4:4","R takes the cursor along")
  -- One screen has two rows.
  bag=open(gameOf(p,false),2)
  walk(bag,{{"down",3},{"down","tab 2"},{"up",3},{"right",4},{"down","cancel"},{"up",4},{"right",8}})
end

-- ------- L and R, and what is remembered
do
  many[#many+1]={4} many[#many+1]={76} many[#many+1]={78}
  local p=player(many)
  local game=gameOf(p,true)
  local bag=open(game,2)
  keys(bag,"right","right","down")
  eq(bag.selection,10,"on the second page")
  keys(bag,"l")
  eq(bag.pocket..":"..bag.selection,"1:4","another pocket, the same slot")
  keys(bag,"r")
  eq(bag.selection,10,"and back on that page")
  keys(bag,"x")
  check(game.closed,"B closes the Bag")
  bag=open(game)
  eq(bag.pocket..":"..bag.selection,"2:10","where it opens again")
  bag:draw()
  -- By touch: the tab, a page, an item.
  bag:mousepressed(2*20,2*10,1)
  eq(bag.pocket..":"..bag.selection,"1:4","a tab by touch")
  bag:mousepressed(2*40,2*10,1)
  bag:mousepressed(2*60,2*175,1)
  eq(bag.selection,16,"the next page by touch")
  bag:mousepressed(2*20,2*175,1)
  eq(bag.selection,10,"and the one before")
  bag:mousepressed(2*140,2*40,1)
  check(bag.chosen==bag.items[8] and bag.actions,"an item by touch opens its menu")
  bag:mousepressed(2*230,2*175,1)
  check(not bag.actions and not bag.chosen,"CANCEL by touch closes it")
  -- The Bag of someone in the party has the same memory.
  local party=Party.new(cart,p,function() end)
  party.game,party.audio=game,game.audio
  keys(party,"z","down","down","z","z")
  eq(party.bag and party.bag.selection,8,"GIVE on the party screen opens it there too")
  keys(party.bag,"z")
  check(not party.bag and party.errand,"the choice goes straight back to the party")
end

-- ------- buttons light up, and letters come one by one
do
  local p=player({{17,2},{76}})
  local game=gameOf(p,true)
  local bag=open(game,1)
  bag:update(1/60)
  keys(bag,"z")
  eq(bag.words.message.text,text:message(10,43,Inventory.name(cart,76)),"the item is selected")
  keys(bag,"z")
  check(bag.flash and bag.actions,"USE lights up first")
  bag:draw()
  for _=1,12 do bag:update(1/60) end
  check(not bag.flash and bag.notice,"after six frames it does it")
  eq(game.log[#game.log],1535,"a Repel can be heard")
  keys(bag,"z")
  check(bag.notice,"A only hurries the letters")
  for _=1,120 do bag:update(1/60) end
  bag:draw()
  eq(Inventory.count(p,76),0,"used")
  keys(bag,"z")
  check(not bag.notice and #bag.items==0,"then the list, without it")
  Inventory.add(p,76)
  bag=open(game,1)
  keys(bag,"z","z")
  eq(bag.notice,text:message(10,63),"another one is still at work")
end

-- ------- machines
do
  local p=player({{378},{425}})
  local bag=open(gameOf(p,true),4)
  keys(bag,"z")
  bag:draw()
  keys(bag,"z")
  eq(bag.notice,text:message(10,59),"Booted up a TM")
  keys(bag,"z")
  check(bag.notice and bag.notice:find(text:message(750,355),1,true),"it contains Roost")
  keys(bag,"z")
  check(bag.question,"for whom?")
  bag:draw()
  keys(bag,"down","z")
  check(not bag.party and not bag.chosen,"No leads back to the list")
  keys(bag,"right","z","z")
  eq(bag.notice,text:message(10,60),"Booted up an HM")
  keys(bag,"z","z","z")
  check(bag.party and bag.party.compat and bag.party.targetPrompt==34,"Yes to the party")
  bag:draw()
  bag.party.cursor=2
  keys(bag,"x")
  check(not bag.party,"B from there to the Bag")
end

-- ------- throwing away
do
  local p=player({{17,3},{18}})
  local bag=open(gameOf(p,true),2)
  keys(bag,"z","right","z","up","z")
  bag:draw()
  eq(bag.question,text:message(10,55,{text:message(224,17),"2"}),"two of them")
  bag:mousepressed(2*220,2*60,1)
  eq(bag.notice,text:message(10,54,{text:message(224,17),"2"}),"Yes by touch")
  eq(Inventory.count(p,17),3,"not gone yet")
  keys(bag,"z")
  eq(Inventory.count(p,17),1,"now they are")
  keys(bag,"right","z","right","z","z","z")
  eq(#bag.items,1,"the only one goes without a number")
  eq(bag.selection,2,"and the cursor stays where it was")
end

-- ------- moving
do
  local p=player(many)
  local bag=open(gameOf(p,true),2)
  keys(bag,"z","right","down","z")
  eq(bag.moving,17,"MOVE")
  bag:draw()
  eq(bag.words.message.text,text:message(10,46,Inventory.name(cart,17)),"says what is moved")
  keys(bag,"left")
  eq(bag.selection,13,"over the edge to the last page")
  keys(bag,"down","right")
  eq(bag.selection,16,"where nothing is")
  keys(bag,"z")
  eq(bag.moving,17,"it can't be put there")
  keys(bag,"up","z")
  check(not bag.moving and bag.items[14]==17 and bag.items[1]==18,"but between the others")
  check(not bag.words.message,"without words left over")
  keys(bag,"z","right","down","z","up")
  eq(bag.at,"cancel","CANCEL is above the right column too")
  keys(bag,"z")
  check(not bag.moving and bag.items[bag.selection]==17,"and leaves everything as it was")
  check(not bag.words.message,"nor here")
end

-- ------- Honey
do
  local SweetScent=require("src.core.game4.field.SweetScent")
  local start,called=SweetScent.start,nil
  SweetScent.start=function(_,slot) called={slot=slot} end
  local p=player({{94,2}})
  local game=gameOf(p,true)
  game.menu={}
  local bag=open(game,1)
  keys(bag,"z","z")
  SweetScent.start=start
  check(called and not called.slot,"Honey smells like Sweet Scent")
  check(game.closed and not game.menu and Inventory.count(p,94)==1,"outside, and one is gone")
end

-- ------- selling
do
  local p=player({{17,120},{92},{450},{328,1}})
  local game=gameOf(p,true)
  local shop=Mart.new(cart,p,function() end)
  shop.game,shop.audio=game,game.audio
  keys(shop,"down","z")
  local bag=shop.bag
  check(bag.selling,"SELL opens the Bag")
  bag:select(8)
  keys(shop,"z")
  eq(bag.notice,text:message(10,76,Inventory.name(cart,450)),"nobody buys the Bicycle")
  keys(shop,"z")
  bag:select(2)
  keys(shop,"z")
  shop:draw()
  keys(shop,"down")
  eq(bag.toss.count,99,"99 at most")
  shop:mousepressed(2*136,2*150,1)
  eq(bag.toss.count,89,"ten less by touch")
  shop:mousepressed(2*140,2*175,1)
  eq(bag.question,text:message(10,78,tostring(89*150)),"what the clerk pays")
  shop:draw()
  keys(shop,"z")
  eq(bag.notice,text:message(10,79,{text:message(224,17),tostring(89*150)}),"sold")
  eq(p.money,1000+89*150,"the money")
  eq(Inventory.count(p,17),31,"for the Potions")
  keys(shop,"z")
  check(shop.bag==bag and not bag.chosen,"and the list again")
  bag:select(1)
  keys(shop,"z")
  check(bag.question and bag.toss.over,"for the only Nugget the price comes at once")
  keys(shop,"x")
  eq(Inventory.count(p,92),1,"No keeps it")
  keys(shop,"x")
  check(not shop.bag and shop.page=="welcome" and shop.greeting,"back to the clerk")
end

-- ------- the menu opens the Bag where it was
do
  local p=player(many)
  p.bag=true
  local game=gameOf(p,false)
  game.effect=function() end
  game.bagPlace={pocket=2,at={[2]=5}}
  local menu=setmetatable({icons={[3]={}},cursor=3},FieldMenu)
  game.menu=menu
  menu:action(game,"z")
  eq(menu.panel and menu.panel.pocket..":"..menu.panel.selection,"2:5","from the field menu")
end
-- What a machine teaches: TM26 is Earthquake.
do
  local game=gameOf(player({{353}}),true)
  local bag=open(game,Inventory.pocket(353))
  keys(bag,"z")
  local written,draw={},bag.font.draw
  bag.font.draw=function(self,what,...) written[#written+1]=what return draw(self,what,...) end
  bag:draw()
  bag.font.draw=nil
  written=" "..table.concat(written," ").." "
  for _,value in ipairs({"10","100"}) do check(written:find(" "..value.." ",1,true),"Earthquake: "..value.." in "..written) end
end
T.finish()
