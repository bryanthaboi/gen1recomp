-- The menus of a battle: whom a move is for, the party with its pages, the
-- Bag, the Ball on the box of a wild Pokémon, and both opponents called back
-- after a lost double battle.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/battle_menus_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold battle menus")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP battle_menus_test (set HEARTGOLD_ROM)") return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Animation=require("src.core.game4.battle.Animation")
local Battle=require("src.core.game4.battle.Battle")
local Inventory=require("src.core.game4.Inventory")
local Panels=require("src.core.game4.battle.PanelInput")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local Targets=require("src.core.game4.battle.Targets")
local Trainer=require("src.core.game4.battle.Trainer")
local check,eq,same=T.check,T.eq,T.same

local function flat(text) return (tostring(text or ""):gsub("%s+"," "):gsub(" $","")) end
local function said(id,values) return flat(Rules.message(cart,197,id,values,true)) end
local function noop() end

local function player(...)
  local p={map=33,x=665,z=404,sprite=0,name="Ethan",trainerId=1,money=5000,box={},seen={},caught={},flags={},
    vars={},settings={1,0,1},inventory={},badges=1,badgeSet={},party={}}
  for i,row in ipairs({...}) do
    p.party[i]={species=19,level=30,moves={150},pid=0,gender=0,ivs={15,15,15,15,15,15},ot="Ethan",otId=1}
    for key,value in pairs(row) do p.party[i][key]=value end
  end
  Roster.prepare(cart,p)
  return p
end
local function log(b)
  b.log={}
  local display=b._display
  b._display=function(self,text,...) self.log[#self.log+1]=flat(text) return display(self,text,...) end
  b.random=function(n) return math.ceil(n/2) end
  return b
end
local function find(b,text)
  for i,line in ipairs(b.log) do if line==text then return i end end
end
local function advance(b)
  for _=1,60 do
    if b.phase=="done" or b.phase=="choose" then return b end
    b:keypressed("z")
    if b.anim or b.printer then b:update(3) end
  end
  error("the battle did not return to a selection")
end
local function keys(b,sequence) for key in sequence:gmatch("%S+") do b:keypressed(key) end end
local function tap(b,r) b:mousepressed((r[1]+r[3]/2)*2,(r[2]+r[4]/2)*2,1) end
-- It only knows Splash.
local function wild(p)
  local b=log(Battle.new(cart,p,19,30))
  b.foe.moves={Rules.move(cart,150,b.foe.pp)}
  return advance(b)
end
local function double(p) return advance(log(Battle.trainer(cart,p,10))) end

-- ------- whom a move is for

local function command(b,id,slot)
  local mon=b.allies[slot]
  mon.moves={Rules.move(cart,id,mon.pp)}
  b:_choose(slot)
  keys(b,"z z z")
end
do
  -- One move for each range, with the places that light up for each of mine.
  local rows={
    {33,0,{2,4},{2,3,4},"one of the others"},
    {382,1,{2,4},{2,4},"Me First",1024},
    {367,0,{1,3},{1,3},"Acupressure",512},
    {270,0,{3},{1},"Helping Hand",256},
    {14,0,{1},{3},"Swords Dance",16},
    {54,0,{1,3},{1,3},"Mist",32},
    {240,0,{1,2,3,4},{1,2,3,4},"Rain Dance",64},
    {75,0,{2,4},{2,4},"Razor Leaf",4},
    {89,0,{2,3,4},{1,2,4},"Earthquake",8},
    {200,0,{1},{3},"Outrage",2},
    {68,0,{1},{3},"Counter",1},
  }
  for _,row in ipairs(rows) do
    local b=double(player({},{}))
    local move=Rules.move(cart,row[1],{})
    if row[6] then eq(move.target,row[6],row[5].." has its range") end
    command(b,row[1],1)
    eq(b.menu,"target",row[5].." shows the page")
    if row[1]~=33 then same(Targets.choices(b),row[3],row[5].." from the left") else check(#Targets.choices(b)>=2,row[5]) end
    keys(b,"x")
    eq(b.menu,"moves",row[5]..": back to the moves")
    b.pendingCommands[1]={kind="move",slot=1}
    b.commandSlot=2 b:_syncActive()
    command(b,row[1],2)
    eq(b.menu,"target",row[5].." shows it for the other one too")
    if row[1]~=33 then same(Targets.choices(b),row[4],row[5].." from the right") end
  end
end
do
  -- The partner can be hit.
  local b=double(player({moves={33}},{moves={150}}))
  command(b,33,1)
  same(Targets.choices(b),{2,3,4},"Tackle can be for the partner")
  eq(b.cursor,4,"it starts at the one on the left")
  keys(b,"right") eq(b.cursor,2,"right")
  keys(b,"down") eq(b.cursor,3,"down to the partner")
  keys(b,"down") eq(b.cursor,5,"and to Cancel")
  keys(b,"z") eq(b.menu,"moves","which goes back")
  keys(b,"z right down z")
  eq(b.commandSlot,2,"chosen")
  local hp=b.allies[2].hp
  command(b,150,2) keys(b,"z")
  advance(b)
  check(b.allies[2].hp<hp,"Tackle hits the partner")
  -- The place is remembered while the move is of the same kind.
  command(b,33,1)
  eq(b.cursor,3,"the last place comes first")
  keys(b,"up z") command(b,150,2) keys(b,"z") advance(b)
  b.foes[1].hp=0
  command(b,33,1)
  eq(b.cursor,2,"even when nobody is there any more")
  keys(b,"z")
  eq(b.menu,"target","there is no one to choose")
end
do
  -- With a finger or the mouse.
  local b=double(player({moves={33}},{moves={150}}))
  b.game={dualScreen=true}
  command(b,33,1)
  tap(b,{0,88,120,56})
  eq(b.menu,"target","the user itself can't be hit")
  tap(b,{136,8,120,72})
  eq(b.pendingCommands[1].target,b.foes[1],"the one on the right")
  b:_choose(1) command(b,33,1)
  tap(b,{8,152,240,40})
  eq(b.menu,"moves","Cancel")
end
do
  -- Alone there is nobody to help, and Encore doesn't ask.
  local b=double(player({},{}))
  b.allies[2].hp=0
  command(b,270,1)
  check(b.menu~="target","no page for a partner who is gone")
  b=double(player({moves={33}},{}))
  local mon=b.allies[1]
  mon.moves={Rules.move(cart,33,mon.pp)}
  mon.volatile.encore=mon.moves[1].key
  b:_choose(1)
  keys(b,"z z")
  check(b.menu~="target" and b.menu~="moves" and b.pendingCommands[1],"Encore goes straight on")
end
do
  -- Nothing left but Struggle.
  local b=wild(player({moves={33}}))
  b.ally.pp["33"]=0
  b:_choose()
  keys(b,"z z")
  eq(b.log[#b.log],said(608,b.ally.name),"has no moves left")
  advance(b)
  check(b.ally.hp<b.ally.maxHp,"and struggles")
  b=double(player({moves={33}},{moves={33}}))
  b.allies[2].pp["33"]=0
  b:_choose(1)
  keys(b,"z z z z")
  eq(b.commandSlot,2,"the other one's turn")
  b.log={}
  keys(b,"z z")
  check(find(b,said(608,b.allies[2].name)),"it is told for the one that has none")
end

-- ------- the party

local egg={species=175,egg=true,level=1}
do
  local p=player({moves={33,39,98}},{species=16,moves={16,28}},egg,{species=16,hp=0,moves={33}},{species=158})
  local b=wild(p)
  keys(b,"z right z")
  local panel=b.panel
  eq(panel.page,"party","the party")
  for i,place in ipairs({1,2,3,4,5}) do
    panel:_go("party",place) keys(b,"z")
    same({panel.page,panel.selected,panel.cursor},{"shift",place,1},"member "..i.." has its menu")
    keys(b,"x")
    same({panel.page,panel.cursor},{"party",place},"and back")
  end
  -- Why nobody of these comes in.
  for place,notice in pairs({[1]=76,[3]=79,[4]=77}) do
    panel:_go("party",place) keys(b,"z z")
    eq(panel.notice,notice,"SHIFT for member "..place)
    keys(b,"z")
    same({panel.page,panel.notice},{"shift"},"and its menu again")
    keys(b,"x")
  end
  b.ally.volatile.trapped=true
  panel:_go("party",2) keys(b,"z z")
  same({panel.notice,panel.named},{78,b.ally},"the one that can't leave")
  keys(b,"z x")
  b.ally.volatile.trapped=nil
  -- An Egg has nothing to look at.
  panel:_go("party",3) keys(b,"z down z")
  same({panel.page,panel.cursor},{"shift",2},"no summary of an Egg")
  keys(b,"right z")
  same({panel.page,panel.cursor},{"shift",3},"nor its moves")
  tap(b,Panels.buttons.shift[2]) eq(panel.page,"shift","nor with a tap")
  keys(b,"x")
  -- SUMMARY and its arrows. The Egg is passed over.
  panel:_go("party",1) keys(b,"z down z")
  same({panel.page,panel.cursor,panel.selected},{"summary",1,1},"SUMMARY")
  keys(b,"z") eq(panel.selected,5,"the one before the first is the last")
  keys(b,"right z") eq(panel.selected,1,"the next one") eq(panel.cursor,2,"the cursor stays")
  keys(b,"z z") eq(panel.selected,4,"without the Egg")
  eq(panel.mon,panel.mons[4],"the page is about it")
  keys(b,"right z")
  same({panel.page,panel.cursor,panel.selected},{"moves",1,4},"its moves")
  keys(b,"x")
  same({panel.page,panel.cursor,panel.selected},{"shift",3,4},"back to its menu, at CHECK MOVES")
  keys(b,"left z x")
  same({panel.page,panel.cursor},{"shift",2},"or at SUMMARY")
  keys(b,"x")
  same({panel.page,panel.cursor},{"party",4},"the list has the cursor on it as well")
  -- CHECK MOVES, the arrows and a move.
  panel:_go("party",1) keys(b,"z down right z")
  eq(panel.page,"moves","CHECK MOVES")
  keys(b,"down right z") eq(panel.page,"moves","an empty place does nothing")
  keys(b,"down") eq(panel.cursor,8,"down to Back") keys(b,"left left z")
  same({panel.page,panel.selected,panel.cursor},{"moves",2,6},"the next one's moves")
  keys(b,"left z") eq(panel.selected,1,"and the one before")
  tap(b,Panels.buttons.moves[2])
  same({panel.page,panel.moveSlot,panel.cursor},{"detail",2,2},"a move")
  keys(b,"left z") eq(panel.moveSlot,1,"another one")
  keys(b,"down z") eq(panel.moveSlot,3,"below")
  tap(b,Panels.buttons.detail[4]) eq(panel.moveSlot,3,"an empty one is no use")
  keys(b,"x")
  same({panel.page,panel.cursor},{"moves",3},"back to the moves, at that one")
  tap(b,Panels.buttons.moves[7]) eq(panel.page,"summary","SUMMARY from there")
  tap(b,Panels.buttons.summary[4]) eq(panel.page,"shift","Back with a finger")
  keys(b,"x x")
  eq(b.panel,nil,"closed")
  -- In.
  keys(b,"z down z")
end
do
  -- The one that is out stands first.
  local b=wild(player({hp=0},{species=16},{species=158}))
  eq(b.active,2,"the second one fights")
  keys(b,"z right z")
  same({b.panel:place(1),b.panel:place(2),b.panel:place(3)},{2,1,3},"it changed places with the first")
  keys(b,"down z z")
  advance(b)
  eq(b.active,3,"the third one comes in")
  keys(b,"z right z")
  same({b.panel:place(1),b.panel:place(2),b.panel:place(3)},{2,3,1},"and is first now")
  eq(b.player.party[1].species,19,"the party stays as it was")
end
do
  -- When somebody has to come in there is no way out of the list.
  local b=wild(player({hp=1},{species=16}))
  b.ally.hp=0
  b:_advance() advance(b)
  if b.options then keys(b,"z") end
  check(b.panel and b.panel.forced,"the next one is asked for")
  eq(b.panel.cursor,1,"at the one that fell")
  keys(b,"x") check(b.panel,"no Cancel")
  tap(b,Panels.buttons.party[7]) check(b.panel,"nor with a finger")
  keys(b,"right z down z") eq(b.panel.page,"summary","but there is time to look")
  keys(b,"x x z z")
  advance(b)
  eq(b.active,2,"in it comes")
end
do
  -- Alone there is nobody to go on to.
  local b=wild(player({},egg))
  keys(b,"z right z z down z z")
  same({b.panel.page,b.panel.selected},{"summary",1},"the arrows do nothing")
  eq(b.panel:_available(1),false,"and look like it")
end

do
  -- In the Battle Frontier the partner's are in the list as well.
  local p=player({},{species=16})
  local b=advance(log(Battle.trainer(cart,p,733,noop,{trainer=734,partner=735})))
  local function list() return Panels.new(cart,p,"party",noop,b) end
  local panel=list()
  same({panel:place(1),panel:place(2),next(panel.theirs)},{1,2},"not with a partner of the story")
  b.frontier=true
  panel=list()
  same({panel:place(1),panel:place(2)},{1,3},"every other place is the partner's")
  eq(panel.mons[2],b:lineup(1)[2][1],"the partner's first one")
  b.panel=panel
  keys(b,"right z z")
  same({panel.notice,panel.named},{80,b.partner},"that one doesn't come at my call")
  keys(b,"z down z right z") eq(panel.selected,4,"arrows go through those of one trainer first")
end

-- ------- items for PP

local function bagWith(p,items) p.inventory={} for id,n in pairs(items) do p.inventory[tostring(id)]=n end end
local function animated(b)
  b.animated=true
  b.heard={}
  b.audio=setmetatable({effect=function(_,id) b.heard[#b.heard+1]=id end},{__index=function() return noop end})
  return b
end
do
  local p=player({moves={33,39}},{species=16,moves={16,28}},egg)
  p.party[2].pp={["16"]=3,["28"]=1}
  bagWith(p,{[38]=1,[39]=1,[40]=1,[154]=1})
  local b=animated(wild(p))
  b.ally.pp["33"]=0
  b:_choose()
  local function open(id)
    if not b.panel then b.menu,b.cursor="command",2 keys(b,"z") end
    b.panel:_go("bag") keys(b,"z")
    for i,item in ipairs(b.panel.items) do if item==id then b.panel.cursor=i end end
    keys(b,"z z")
    same({b.panel.page,b.panel.medicine,b.panel.cursor},{"party",id,1},"who gets item "..id)
  end
  open(38)
  keys(b,"right z")
  same({b.panel.page,b.panel.selected,b.panel.cursor},{"restore",2,1},"an Ether asks which move")
  keys(b,"x")
  same({b.panel.page,b.panel.cursor,b.panel.medicine},{"party",2,38},"back to the list")
  keys(b,"z down z") eq(b.panel.notice,nil,"no move there")
  keys(b,"up right z")
  local panel=b.panel
  eq(b.heard[#b.heard-1],"heal","heard at once")
  check(panel.rise and not panel.notice,"counted up")
  eq(p.party[2].pp["28"],11,"ten PP")
  eq(p.party[2].pp["16"],3,"for that move only")
  panel:update(4/30) eq(panel.mon.pp["28"],5,"one every frame")
  keys(b,"z") check(panel.rise,"the keys wait")
  panel:update(1)
  eq(panel.notice,87,"PP was restored")
  eq(Inventory.count(p,38),0,"used up")
  keys(b,"z")
  check(b.panel~=panel and b.phase~="choose","then the turn goes on")
  b.animated=false advance(b) b.animated=true

  -- One that is out, with a Leppa Berry.
  b.ally.pp["33"]=0
  b:_save() b:_choose()
  open(154)
  keys(b,"z right z")
  eq(b.panel.notice,81,"nothing to restore for the second move")
  eq(b.panel.page,"restore","told right there")
  keys(b,"z")
  same({b.panel.page,b.panel.cursor,b.panel.medicine},{"bag",1},"and the Bag opens anew")
  eq(Inventory.count(p,154),1,"the berry is still there")
  open(154)
  keys(b,"z z")
  b.panel:update(1)
  same({b.panel.notice,b.ally.pp["33"]},{87,10},"it can use the move again")
  keys(b,"z") b.animated=false advance(b) b.animated=true
  eq(b.ally.pp["33"],10,"after the turn as well") -- it used no move

  -- An Egg, and one under Embargo.
  open(39)
  keys(b,"down z") eq(b.panel.notice,81,"an Egg has no use for it")
  keys(b,"z")
  b.ally.volatile.embargo=5
  open(39)
  keys(b,"z")
  same({b.panel.page,b.panel.notice},{"party",95},"Embargo comes before the question")
  keys(b,"z") eq(b.panel.page,"bag","the Bag again")
  -- All moves together, without a question. Even one that fell.
  p.party[2].pp={["16"]=3,["28"]=1} p.party[2].hp=0
  keys(b,"x")
  open(40)
  keys(b,"right z")
  panel=b.panel
  eq(panel.page,"restore","an Elixir shows the moves")
  panel:update(2/30)
  same({panel.mon.pp["16"],panel.mon.pp["28"]},{5,3},"all count up together")
  panel:update(1)
  same({panel.notice,p.party[2].pp["16"],p.party[2].pp["28"]},{87,13,11},"PP for all of them")
end
do
  -- After Transform it is the own move that gets them.
  local p=player({species=132,moves={144,33}})
  local b=wild(p)
  b.ally.pp["33"]=5
  b:_save()
  b.ally.volatile.original={moves=b.ally.moves,pp=b.ally.pp,ivs={}}
  b.ally.moves,b.ally.pp={Rules.move(cart,45,{})},{["45"]=5}
  bagWith(p,{[38]=1})
  check(b:useItem(38,1,33),"an Ether for one that is transformed")
  same({b.ally.pp["45"],b.ally.volatile.original.pp["33"]},{5,15},"the borrowed move gets nothing")
end

-- ------- the Bag

do
  local p=player({hp=5},{species=16,hp=4})
  bagWith(p,{[17]=1,[26]=1,[25]=1,[24]=1,[43]=1,[30]=1,[31]=1,[32]=1,[57]=2,[65]=1,[4]=5})
  local b=wild(p)
  keys(b,"z left z")
  local panel=b.panel
  same({panel.page,panel.cursor,panel.used},{"bag",1},"nothing was used yet")
  keys(b,"down down") eq(panel.cursor,5,"the button is there")
  keys(b,"z") eq(panel.page,"bag","but does nothing")
  tap(b,Panels.buttons.bag[5]) eq(panel.page,"bag","nor with a finger")
  keys(b,"up up z")
  same({panel.page,panel.sheets,panel.sheet},{"pocket",2,1},"two pages")
  keys(b,"right right") same({panel.sheet,panel.cursor},{2,1},"past the edge comes the next page")
  keys(b,"left") same({panel.sheet,panel.cursor},{1,1},"or the last one")
  keys(b,"down down down") eq(panel.cursor,9,"down to Back")
  keys(b,"up") eq(panel.cursor,5,"and to where it came from")
  keys(b,"up right z") local item=panel.item
  keys(b,"x") same({panel.page,panel.cursor},{"pocket",4},"back at the item")
  keys(b,"x") eq(panel.cursor,1,"back at the pocket")
  keys(b,"z") eq(panel.cursor,4,"the place is kept")
  keys(b,"x x z") -- closed and open again
  panel=b.panel
  keys(b,"z") eq(panel.cursor,1,"but not if nothing was used")
  -- Choosing somebody for it is enough, even without going through with it.
  keys(b,"right down z")
  eq(panel.item,item,"the same item")
  keys(b,"z") eq(panel.page,"party","who gets it")
  keys(b,"x") same({panel.page,panel.cursor},{"bag",1},"the Bag from the start")
  keys(b,"x")
  b.cursor=1 keys(b,"left z z") eq(b.panel.cursor,4,"the place is kept now")
  keys(b,"z z right z")
  advance(b)
  eq(select(1,b:lastItem()),Inventory.count(p,item)>0 and item or nil,"the last one is forgotten when it runs out")
  -- An X item stays.
  keys(b,"z left z") b.panel:_go("bag",4) keys(b,"z z z")
  advance(b)
  same({b:lastItem()},{57,4},"the item used last")
  keys(b,"z left z")
  panel=b.panel
  same({panel.cursor,panel.used},{4,57},"the pocket used last")
  keys(b,"down left z")
  same({panel.page,panel.item,panel.pocket},{"item",57,4},"one press to it")
  keys(b,"x") eq(panel.items[panel.cursor],57,"Back shows it in its pocket")
  keys(b,"x x")
  -- The next battle starts at the first pocket and still knows the item.
  b=wild(p)
  keys(b,"z left z")
  same({b.panel.cursor,b.panel.used},{1,57},"in the next battle")
  keys(b,"x")
  b.random=function(n) return n end
  check(b:useItem(4),"a Ball")
  advance(b)
  same({b:lastItem()},{4,2},"is remembered too")
  eq(p.lastItem,nil,"nothing of it is saved")
end
do
  -- Embargo.
  local p=player({hp=5},{species=16,hp=4})
  bagWith(p,{[17]=2,[57]=1,[55]=1,[63]=1,[4]=1})
  local b=animated(wild(p))
  b.ally.volatile.embargo=5
  local function use(pocket,id)
    b.panel=nil b:_choose() keys(b,"z left z") b.panel:_go("bag",pocket) keys(b,"z")
    for i,item in ipairs(b.panel.items) do if item==id then b.panel.cursor=i end end
    keys(b,"z z")
  end
  use(4,57)
  same({b.panel.page,b.panel.notice},{"item",46},"X Attack")
  eq(b.panel.named.name[1],b.ally.name,"names the one it is about")
  keys(b,"z") eq(b.panel.page,"item","stays there")
  use(4,55) check(not b.panel and b.ally.side.state.mist,"Guard Spec. works")
  b=animated(wild(p)) b.ally.volatile.embargo=5
  use(4,63) eq(b.result,"fled","a Poké Doll too")
  -- For one that waits it is no matter.
  b=wild(p) b.ally.volatile.embargo=5
  check(not b:useItem(17,1) and b:useItem(17,2),"medicine for the other one")
  -- With a trainer there.
  bagWith(p,{[63]=1})
  b=animated(advance(log(Battle.trainer(cart,p,20))))
  use(4,63)
  same({b.panel.page,b.panel.notice,b.panel.bank},{"item",37,40},"there is a time and place for everything")
  check(flat(Rules.message(cart,40,37,{"Ethan"},true)):find("Ethan!",1,true),"in Oak's words")
  eq(Inventory.count(p,63),1,"it is kept")
end

-- ------- what is heard

do
  local b=animated(wild(player({moves={33}},{species=16})))
  b.game={dualScreen=true}
  b:_choose()
  keys(b,"z") b.heard={}
  keys(b,"right") same(b.heard,{1500},"moving the cursor")
  keys(b,"z") same(b.heard,{1500,1501},"pressing a button")
  keys(b,"z") keys(b,"down") keys(b,"z")
  same(b.heard,{1500,1501,1501,1500,1501},"the summary opens without a cry")
end

-- ------- the Ball on the box

do
  local p=player({species=16})
  eq(wild(p).familiar,false,"never caught")
  p.caught["19"]=true
  check(wild(p).familiar,"caught before")
  local b=Battle.trainer(cart,p,20)
  p.caught[tostring(b.foe.species)]=true
  eq(Battle.trainer(cart,p,20).familiar,false,"never with a trainer")
end

-- ------- a lost double battle

do
  -- Two trainers side by side with something to say after a win.
  check(Trainer.text(cart,260,20) and Trainer.text(cart,263,20),"both have")
  local p=player({hp=1},{hp=0})
  local b=log(Battle.trainer(cart,p,260,noop,263))
  advance(b)
  animated(b)
  b.audio.fanfarePlaying,b.audio.cryPlaying,b.audio.effectPlaying=function() return false end,function() return false end,function() return false end
  b.game={player=p}
  b.ally.hp=0
  b:_beaten()
  local together,alone,spoke
  for _=1,3000 do
    b:update(1/30)
    if b.phase=="done" then break end
    local a=b.anim
    if a and a.kind=="recall" then
      if a.parts then together=a else alone=true end
    end
    if b.visitor and not spoke then spoke=b.called[b.foes[1]] and b.called[b.foes[2]] end
    if not b.anim then b:keypressed("z") end
  end
  check(together and #together.parts==2 and not alone,"both go back at once")
  eq(together.parts[1].hpOut,together.parts[2].hpOut,"their boxes leave together")
  eq(#together.sounds,#together.parts[1].sounds+#together.parts[2].sounds,"with all that is heard")
  check(spoke,"before their trainer steps in")
end

T.finish()
