-- The Pokémon Storage System from the first key to the last: every mode, what
-- it refuses, the pen, names and wallpapers. Needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold Boxes")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
local eq,check=T.eq,T.check
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local original=love
love=require("tests.gen4.support.screens").love()
local Boxes=require("tests.gen4.support.boxes")
local Storage=require("src.core.game4.boxes.Storage")
local Inventory=require("src.core.game4.Inventory")
local Mail=require("src.core.game4.Mail")
local at=Boxes.slot

local function player(more)
  local p={seen={},caught={},name="ETHAN",trainerId=12345,sprite=0,flags={},map=60,settings={1,0,0,0,0,0},
    inventory={["17"]=3},party={
      {species=155,level=14,moves={33,43},pid=1},
      {species=16,level=20,moves={33},pid=77,item=17},
      {species=175,level=1,egg=true,eggCycles=8,moves={45},pid=3}},box={}}
  for i=1,8 do p.box[i]={species=i*7,level=10+i,moves={33},pid=i*99,pcSlot=i,item=i%3==0 and 18+i or nil} end
  for k,v in pairs(more or {}) do p[k]=v end
  return p
end
local function name(b,id) return Inventory.name(cart,id) end
-- Two never hold the same place, and all that is boxed has one.
local function whole(p,count,what)
  local taken,n={},0
  for _,record in ipairs(p.box) do
    check(record.pcSlot and not taken[record.pcSlot],what..": each has a place of its own")
    taken[record.pcSlot or 0]=true
    n=n+1
  end
  eq(n+#p.party,count,what..": nobody is lost")
end

-- ------- MOVE POKÉMON
do
  local p=player()
  local first,second=p.box[1],p.box[2]
  local b=Boxes.open(cart,p,2)
  eq(b.pc.at,0,"the hand starts on the first")
  eq(b.pc.info,first,"who is shown above")
  -- With the pen: onto a free place, then onto somebody.
  local x,y=at(0)
  b:drag(x,y,{x+40,y+40},{at(20)})
  eq(first.pcSlot,21,"dragged to a free place")
  b:keys("x")
  x,y=at(1)
  b:drag(x,y,{at(2)})
  check(second.pcSlot==3 and p.box[3].pcSlot==2,"two change places")
  whole(p,11,"the pen")

  -- Off the board it goes back.
  p=player()
  b=Boxes.open(cart,p,2)
  x,y=at(0)
  b:drag(x,y,{230,20})
  eq(p.box[1].pcSlot,1,"dropped nowhere, it returns")

  -- The party's panel.
  p=player()
  first=p.party[1]
  b=Boxes.open(cart,p,2):tap(40,180)
  check(b.pc.partyOpen,"PARTY PKMN")
  eq(b.pc.info,first,"the first of the party")
  b:drag(36,72,{36,96})
  eq(p.party[3],first,"places in the party change")
  b=Boxes.open(cart,player({party={player().party[1],player().party[2]}}),2):tap(40,180)
  p=b.game.player
  first=p.party[1]
  b:drag(36,72,{130,120},{at(20)})
  eq(#p.party,1,"out of the party by pen")
  eq(first.pcSlot,21,"where it was dropped")
  whole(p,10,"from the party")

  -- MOVE carries it over the row of Boxes.
  p=player()
  first=p.box[1]
  b=Boxes.open(cart,p,2):keys("z","z")
  check(b.pc.carry=="mon","MOVE has it in the hand")
  b:keys("up","right","right","z")
  eq(first.pcSlot,61,"into the first place of the third Box")
  eq(b.pc.store.active,0,"the open Box stays")
  whole(p,11,"by the row")
  -- A Box that is full doesn't take it.
  p=player()
  for i=9,38 do p.box[i]={species=16,level=5,moves={33},pid=i,pcSlot=i+22} end
  b=Boxes.open(cart,p,2):keys("z","z","up","right","z")
  eq(b:sound(),1523,"a full Box refuses")
  eq(p.box[1].pcSlot,1,"it stays where it was")
end

-- ------- what stays in the party
do
  local p=player()
  p.party[2].hp=0
  local b=Boxes.open(cart,p,0):keys("z","z")
  check(b:asked(6),"the last one that can fight stays")
  eq(b:sound(),1523,"with a sound")
  eq(#p.party,3,"nobody left")
  b:keys("z")
  check(b.pc:menuOpen(),"back to the menu")

  p=player()
  p.party[1].capsule=1
  b=Boxes.open(cart,p,0):keys("z","z")
  check(b:asked(29),"nor with a Ball Capsule")
  p=player()
  Mail.give(p.party[1],Mail.copy(Mail.kenya(cart)))
  b=Boxes.open(cart,p,0):keys("z","z")
  check(b:asked(30),"nor with a letter")
  eq(#p.party,3,"all are still there")
  b=Boxes.open(cart,p,2):tap(40,180)
  b:drag(36,72,{130,120},{at(20)})
  eq(#p.party,3,"the pen can't put it there either")
end

-- ------- DEPOSIT
do
  local p=player()
  local first=p.party[1]
  first.hp,first.status=1,"poison"
  local b=Boxes.open(cart,p,0)
  check(b:asked(18,"side"),"Which one?")
  b:keys("z")
  check(b:asked(0,"side",require("src.core.game4.Dialogue").new(cart):message(237,155)),"who is selected")
  b:keys("z")
  check(b:asked(19,"side"),"Deposit where?")
  b:keys("right","z")
  check(#p.party==2 and first.pcSlot==31,"into the second Box")
  check(first.hp==first.maxHp and not first.status,"it is healed")
  whole(p,11,"DEPOSIT")
  -- By pen, onto the open Box.
  p=player()
  first=p.party[1]
  b=Boxes.open(cart,p,0):drag(36,72,{120,120},{at(28)})
  eq(first.pcSlot,29,"dropped into the open Box")
  -- All eighteen are full.
  p=player()
  for i=9,540 do p.box[i]={species=16,level=5,moves={33},pid=i,pcSlot=i} end
  b=Boxes.open(cart,p,0):keys("z","z","z")
  check(b:asked(38) or b:asked(13) or b:asked(38,"side"),"The Box is full")
  eq(#p.party,3,"nobody left")
end

-- ------- WITHDRAW
do
  local p=player()
  local first=p.box[1]
  local b=Boxes.open(cart,p,1):keys("z","z")
  check(p.party[4]==first and not first.pcSlot,"to the end of the party")
  whole(p,11,"WITHDRAW")
  p=player()
  first=p.box[1]
  local x,y=at(0)
  b=Boxes.open(cart,p,1):drag(x,y,{120,100},{236,108})
  eq(p.party[4],first,"onto the party's panel by pen")
  while #p.party<6 do p.party[#p.party+1]={species=16,level=5,moves={33},pid=#p.party} end
  b=Boxes.open(cart,p,1):keys("right","z","z")
  check(b:asked(5) or b:asked(39),"Your party is full")
  eq(#p.party,6,"no seventh")
end

-- ------- RELEASE
do
  local p=player()
  local gone=p.box[1]
  local b=Boxes.open(cart,p,2):keys("z","up","up","z")
  check(b:asked(2),"Release this Pokémon?")
  b:keys("z")
  eq(p.box[1],gone,"NO is the first answer")
  check(b.pc:menuOpen(),"and leads back")
  b:keys("z","up","z")
  check(b:asked(3,"low",require("src.core.game4.Dialogue").new(cart):message(237,7)),"was released")
  b:keys("z")
  check(b:asked(4,"low",require("src.core.game4.Dialogue").new(cart):message(237,7)),"Bye-bye")
  b:keys("z")
  eq(#p.box,7,"one less")
  eq(b.pc.info,nil,"nobody is shown")
  check(not b.pc.words.low,"and nothing is said")

  -- From the party, where the others move up.
  p=player()
  local second=p.party[2]
  b=Boxes.open(cart,p,2):tap(40,180):keys("z","up","up","z","up","z","z","z")
  check(#p.party==2 and p.party[1]==second,"from the party")
  -- Refusals.
  p=player()
  b=Boxes.open(cart,p,2):tap(40,180)
  b:tap(36,96):keys("up","up","z")
  check(b:asked(31),"not an Egg")
  p.party[2].hp=0
  b=Boxes.open(cart,p,2):tap(40,180):keys("z","up","up","z")
  check(b:asked(6),"not the last one that can fight")
  eq(#p.party,3,"all three stay")
end

-- The one that alone knows such a move comes back.
do
  local moves=cart:tableAt(14,0x122C0,8)
  for i=1,7,2 do
    local move=moves:byte(i)+moves:byte(i+1)*256
    local p=player()
    p.box[1].moves={33,move}
    local b=Boxes.open(cart,p,2):keys("z","up","up","z","up","z")
    check(b:asked(32,"low",require("src.core.game4.Dialogue").new(cart):message(237,7)),"came back with "..move)
    b:keys("z")
    check(b:asked(33),"Was it worried?")
    b:keys("z")
    eq(#p.box,8,"it is still there")
    p.party[1].moves={move}
    check(not Storage.new(cart,p):needed(0),"another one knows it")
  end
end

-- ------- HELD ITEMS
do
  local p=player({inventory={["217"]=1}})
  local b=Boxes.open(cart,p,2):keys("right","right","z","down","down","z")
  local id=p.box[3].item
  check(b:asked(23,"low",name(b,id)),"Take this?")
  b:keys("z")
  check(b:asked(15,"low",name(b,id)),"Took it")
  check(not p.box[3].item and p.inventory[tostring(id)]==1,"it is in the Bag")
  b:keys("z","z")
  check(b.pc.detail,"without one the Bag opens")
  eq(b.pc.detail.recipient,p.box[3],"for this one")
  -- GIVE in the Bag's own menu.
  b:keys("z")
  for _=1,6 do if b.pc.detail then b:keys("z") end end
  check(not b.pc.detail,"which closes with what was picked")
  check(b:asked(16,"low",name(b,217)),"is now being held")
  check(p.box[3].item==217 and not p.inventory["217"],"out of the Bag")
  b:keys("z","z","z","z","z")
  check(b.pc.detail,"the Bag again")
  b.pc.detail.taker(112)
  b:run()
  check(b:asked(55,"low",name(b,112)),"the Griseous Orb is for one alone")
  eq(p.box[3].item,nil,"it got nothing")

  -- An Egg, a letter.
  p=player()
  b=Boxes.open(cart,p,2):tap(40,180):tap(36,96):keys("down","down","z")
  check(b:asked(34),"an Egg can't hold one")
  Mail.give(p.party[1],Mail.copy(Mail.kenya(cart)))
  b=Boxes.open(cart,p,2):tap(40,180):keys("z","down","down","z")
  check(b:asked(24),"letters are not taken here")
  -- No room.
  p=player()
  p.inventory[tostring(p.box[3].item)]=999
  b=Boxes.open(cart,p,2):keys("right","right","z","down","down","z","z")
  check(b:asked(14),"The Bag is full")
  check(p.box[3].item,"so it keeps it")
end

-- ------- MOVE ITEMS
do
  local p=player()
  local x,y=at(2)
  local id,other=p.box[3].item,p.box[6].item
  local b=Boxes.open(cart,p,3)
  b:drag(x,y,{at(5)})
  check(p.box[3].item==other and p.box[6].item==id,"two items change places")
  b=Boxes.open(cart,p,3):drag(x,y,{at(0)})
  check(not p.box[3].item and p.box[1].item==other,"one is handed over")
  eq(p.box[1].pcSlot,1,"nobody moved")
  -- Into the Bag with the keys.
  b=Boxes.open(cart,p,3):keys("z","z")
  check(b:asked(26,"low",name(b,other)),"Put it away?")
  b:keys("z")
  check(b:asked(27,"low",name(b,other)),"Placed in the Bag")
  check(not p.box[1].item and p.inventory[tostring(other)]==1,"it is there")
  -- From a member of the party to one in the Box.
  p=player()
  b=Boxes.open(cart,p,3):tap(40,180)
  b:drag(76,80,{140,120},{at(0)})
  check(not p.party[2].item and p.box[1].item==17,"from the party to the Box")
  -- An Egg takes none.
  p=player()
  b=Boxes.open(cart,p,3):tap(40,180)
  b:drag(76,80,{36,96})
  check(p.party[2].item==17 and not p.party[3].item,"an Egg takes none")
  -- With the row of Boxes.
  p=player()
  b=Boxes.open(cart,p,3):tap(130,180):keys("right","right","z","left","z")
  check(p.box[2].item==21 and not p.box[3].item,"beside the row too")
end

-- ------- the row of Boxes with its menu
do
  local p=player()
  local b=Boxes.open(cart,p,2):tap(84,20)
  check(b:asked(7,"side"),"What do you want to do?")
  b:keys("right","right","down","z")
  eq(b.pc.store.active,b.pc.store.trayBox,"CHANGE BOX")
  check(p.activeBox and p.activeBox>1,"which stays open next time")
  b=Boxes.open(cart,p,1)
  eq(b.pc.store.active,p.activeBox-1,"in every mode")

  p=player()
  b=Boxes.open(cart,p,2):tap(84,20):tap(210,124)
  check(b:asked(10,"side"),"Pick the wallpaper")
  b:keys("right","down","z")
  eq(p.boxWallpapers["1"],1,"CITY")
  -- The last eight have to be won.
  for _,won in ipairs({false,true}) do
    p=player({wallpapers=won and {["0"]=true} or nil})
    b=Boxes.open(cart,p,2):tap(84,20):tap(210,124)
    for _=1,4 do b:tap(245,40) end
    local paper=b.pc.paper
    eq(paper,16,"the first of them")
    b:keys("down","z")
    if won then eq(p.boxWallpapers and p.boxWallpapers["1"],16,"won")
    else check(not p.boxWallpapers,"locked");eq(b:sound(),1523,"and refused") end
  end

  p=player()
  b=Boxes.open(cart,p,2):tap(84,20):tap(210,148)
  local screen=b.pc.detail
  check(screen and screen.max==8,"a name of eight letters")
  screen.name={"B","I","R","D","S"}
  screen:onAccept()
  b:run()
  eq(p.boxNames["1"],"BIRDS","NAME")
  eq(b.pc.store:name(0,b.game.dialogue),"BIRDS","shown from now on")
  eq(b.pc.store:name(1,b.game.dialogue),"BOX 2","the others keep theirs")
  b.pc.store:rename(0,"  ")
  eq(p.boxNames["1"],"BIRDS","an empty one changes nothing")
end

-- ------- leaving
do
  for mode=0,3 do
    local b=Boxes.open(cart,player(),mode):keys("x")
    check(b:asked(12),"Continue Box operations? "..mode)
    b:keys("x")
    check(b.over,"B is NO, and that leaves "..mode)
    b=Boxes.open(cart,player(),mode):keys("x","z")
    check(not b.over and not b.pc.prompt,"YES goes on "..mode)
  end
end

-- ------- the pages above, and one screen
for _,dual in ipairs({true,false}) do
  local p=player()
  local b=Boxes.open(cart,p,2,{dual=dual})
  eq(b.pc.view,2,"the Boxes first")
  b:keys("select")
  eq(b.pc.view,dual and 2 or 1,"SELECT turns to the other page with one screen")
  b:keys("select","z","down","z")
  check(b.pc.detail,"the summary")
end

T.finish()
love=original
