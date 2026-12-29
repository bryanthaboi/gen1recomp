-- Letters and Berry Pots from the real party menu, Bag and PC. Needs
-- HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold mail in the menus")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
local function noop() end
love=setmetatable({image={newImageData=function() return {setPixel=noop,setFilter=noop,release=noop} end}},
  {__index=require("tests.love_stub")})
local graphics={}
local thing={setFilter=noop,setWrap=noop,setTexture=noop,release=noop,send=noop,setViewport=noop}
for _,name in ipairs({"newImage","newQuad","newMesh","newShader","newCanvas"}) do graphics[name]=function() return thing end end
love.graphics=setmetatable(graphics,{__index=function() return noop end})
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
require("src.core.Input"):init()
local Bag=require("src.core.game4.Bag")
local BerryPots=require("src.core.game4.BerryPots")
local Dialogue=require("src.core.game4.Dialogue")
local Inventory=require("src.core.game4.Inventory")
local Mail=require("src.core.game4.Mail")
local PC=require("src.core.game4.field.PC")
local Party=require("src.core.game4.Party")
local Profile=require("src.core.game4.Profile")
local check,eq=T.check,T.eq
local ORAN,POTS=155,470

local p,g
local function fresh()
  p=Profile.new(0,"Ethan")
  p.party={{species=155,level=20,moves={33},isStarter=true},{species=16,level=10,moves={33},nickname="Birdie"},
    {species=175,egg=true,level=1,moves={33}}}
  p.flags,p.vars,p.seen={},{},{["155"]=true}
  g={cart=cart,player=p,dialogue=Dialogue.new(cart),effect=noop,audio={effect=noop,cry=noop}}
end
local function run(count)
  for _=1,count do
    if g.menu then g.menu:update(1/30) end
    if g.pc then g.pc:update(1/30) end
  end
end
local function key(k,count)
  if g.pc then g.pc:action(k) else g.menu:keypressed(k) end
  run(count or 12)
end
local function touch(x,y,count)
  if g.pc then g.pc:pointer(x,y) else g.menu:mousepressed(2*x,2*y,1) end
  run(count or 12)
end
local function open(class,...)
  g.menu=class.new(cart,p,function() g.menu=nil end,...)
  g.menu.game,g.menu.audio=g,g.audio
  return g.menu
end
-- Writes the first line that comes along.
local function write(label)
  check(g.pc and g.pc.writing,label)
  g.stylus=false
  run(20)
  key("z",40) key("right",40) key("z",60) key("z",60) key("z",80)
  key("down",20) key("z",40) key("z",80) key("escape",40) key("z",60)
end

-- ------- the party menu
fresh()
do
  Mail.give(p.party[1],Mail.copy(Mail.kenya(cart)))
  local menu=open(Party)
  key("z")
  eq(menu.buttons[3][5],131,"MAIL where ITEM was")
  key("down") key("down") key("z")
  eq(#menu.buttons,3,"read, take or leave")
  key("z",40)
  check(g.pc~=nil,"the letter opens")
  key("z",40)
  check(not g.pc and g.menu==menu,"and closes over the party")
  key("z") key("down") key("down") key("z")
  touch(192,64,150)
  check(menu.errand and menu.errand.prompt,"taking it asks for the PC")
  touch(210,90,150) key("z",10)
  check(not menu.errand and #p.mailbox==1 and not p.party[1].item,"where it goes")
  key("z")
  eq(menu.buttons[3][5],130,"ITEM is back")
  key("x")
  -- GIVE from the party opens the Bag, and the Bag comes back here.
  Inventory.add(p,140,2) Inventory.add(p,ORAN)
  key("z") key("down") key("down") key("z") key("z",20)
  check(menu.bag~=nil,"the Bag opens")
  key("l") key("l") key("l")
  eq(menu.bag.pocket,6,"it has letters")
  key("z",20)
  check(not menu.bag,"the Bag is gone")
  write("and the letter is written")
  run(150) key("z",20)
  check(p.party[1].item==140 and p.party[1].mail,"then it is held")
  eq(Inventory.count(p,140),1,"one paper less")
  local letter=p.party[1].mail
  -- Changing places takes the letter along.
  key("z") key("down") key("z") key("right") key("z",80)
  check(p.party[2].mail==letter,"letters go with their Pokémon")
end

-- ------- the Bag
fresh()
do
  Inventory.add(p,140) Inventory.add(p,ORAN)
  Mail.give(p.party[1],Mail.copy(Mail.kenya(cart)))
  local menu=open(Bag)
  menu:select(6)
  key("z")
  T.same(menu.actions,{16,1,3,75,8},"CHECK, TRASH, GIVE, MOVE and CANCEL")
  key("z",40)
  check(g.pc and not g.pc.writing,"the paper is shown")
  key("z",40)
  check(not g.pc,"and put back")
  key("z") key("down") key("z")
  check(menu.party~=nil,"whom to give it to")
  key("z",150)
  key("z",20)
  check(p.party[1].mail and Inventory.count(p,140)==1,"one letter is enough")
  menu:select(5)
  key("z") key("down") key("z") key("z",150)
  key("z",20)
  check(p.party[1].mail and Inventory.count(p,ORAN)==1 and not menu.party,"no Berry with a letter")
  menu:select(6)
  key("z") key("down") key("z") key("right") key("z",20)
  write("a letter for Birdie")
  run(150) key("z",20)
  check(p.party[2].mail and p.party[2].item==140,"Birdie has it")
  check(g.menu==menu and not menu.party and #menu.items==0,"back in the Bag")
end

-- ------- the Berry Pots
fresh()
do
  local now=1800000000
  BerryPots.clock=function() return now end
  Inventory.add(p,POTS) Inventory.add(p,ORAN) Inventory.add(p,79) Inventory.add(p,95)
  local menu=open(Bag)
  menu:select(8)
  key("z") key("z",20)
  local pots=g.pc
  check(pots and pots.plants,"USE opens the pots")
  key("z",20) key("z",30)
  local bag=pots.bag
  check(bag and bag.pocket==1,"the Bag for mulch")
  key("r",4)
  eq(bag.pocket,1,"no other pocket")
  touch(100,16)
  eq(bag.pocket,1,"by touch neither")
  key("z")
  eq(bag.words.message.text,g.dialogue:message(10,106,Inventory.name(cart,79)),"a Repel doesn't go into a pot")
  key("z") check(bag.chosen==79,"and A doesn't help") key("x")
  key("right") key("z") key("z",30)
  eq(BerryPots.mulched(BerryPots.pot(p,1)),95,"mulch does")
  key("z",20) key("z",20) key("z",30)
  eq(pots.bag and pots.bag.pocket,5,"the Bag for a Berry")
  key("z") key("z",30)
  eq(BerryPots.stage(BerryPots.pot(p,1)),1,"planted")
  key("z",20) key("x",30)
  check(not g.pc and g.menu==menu,"back in the Bag")
end

-- ------- the PC
fresh()
do
  Mail.give(p.party[1],Mail.copy(Mail.kenya(cart)))
  local text=g.dialogue
  local Boxes=require("tests.gen4.support.boxes")
  local pc=PC.new(g,function() end,0)
  Boxes.press(pc,"z","z")
  eq(pc.words.low,text:message(25,30),"no letters in a Box")
  eq(#p.party,3,"it stays")
  -- MOVE ITEMS, on the party's panel.
  pc=PC.new(g,function() end,3)
  Boxes.press(pc)
  pc:pointer(40,180)
  Boxes.press(pc,"z","z")
  eq(pc.words.low,text:message(25,24),"nor are they taken here")
  check(not pc.store:canSwap(30,31),"or moved")
  check(p.party[1].item==137 and p.party[1].mail and not p.party[2].item,"the letter is where it was")
end
T.finish()
