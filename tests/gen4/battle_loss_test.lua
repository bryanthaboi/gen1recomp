-- Lost battles, and items that both sides use in one turn.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/battle_loss_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold lost battles")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish() return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Battle=require("src.core.game4.battle.Battle")
local Roster=require("src.core.game4.battle.Roster")
local Trainer=require("src.core.game4.battle.Trainer")
local Rules=require("src.core.game4.battle.Rules")
local eq,check=T.eq,T.check

local function record(species,level,moves)
  return {species=species,level=level,moves=moves or {33},pid=7,ability=0,
    ivs={20,20,20,20,20,20},ot="Ethan",otId=12345}
end
local function player(party)
  local p={name="Ethan",trainerId=12345,sprite=0,map=402,money=1000,party=party,box={},seen={},caught={},
    flags={},vars={},settings={1,1,1},inventory={},badges=8,badgeSet={}}
  for i=0,7 do p.badgeSet[tostring(i)]=true end
  Roster.prepare(cart,p)
  return p
end
local function text(b,id,...) return (b:_text(id,{...})) end

-- One against one with a trainer who has rest left.
local function duel(mine,theirs,rest,more)
  local party={record(mine[1],mine[2],mine[3])}
  for _,row in ipairs(more or {}) do party[#party+1]=record(row[1],row[2],row[3]) end
  local b=Battle.trainer(cart,player(party),5,function() end)
  local list={}
  for i,row in ipairs({theirs,unpack(rest or {})}) do
    list[i]=Rules.mon(cart,row[1],row[2],nil,row[3],20)
    list[i].gender=0
  end
  b.trainer.party,b.trainer.flags,b.trainer.items=list,0,{}
  b.random=function(n) return math.ceil(n/2) end
  b:put(2,1,list[1],1)
  b.said={}
  local display,finish=b._display,b._finish
  b._display=function(self,words,...) self.said[#self.said+1]=words return display(self,words,...) end
  b._finish=function(self,result,words,again)
    if not again then self.said[#self.said+1]=words end
    return finish(self,result,words,again)
  end
  for _=1,200 do if b.phase=="choose" then break end b:_advance() end
  b.said={}
  return b
end
local function rest(b)
  for _=1,300 do
    if b.phase=="choose" or b.phase=="done" then return end
    if b.levelWindow then b:keypressed("z") end
    b:_advance()
  end
end
local function at(b,words)
  for i,line in ipairs(b.said) do if line==words then return i end end
  return 0
end
local TACKLE,SPLASH,EXPLOSION=33,150,153

-- ------- losing

local function losing(id,more)
  local b=duel({19,5,{TACKLE}},{16,30,{TACKLE}},more)
  b.trainer.id=id
  b.ally.hp,b.ally.speed=1,1
  b:_act(b.moves[1],b.foe)
  rest(b)
  return b,b.said
end

do
  local b,said=losing(5)
  eq(b.result,"lost")
  local fine=Rules.fine(b.player)
  eq(fine,5*4*30,"the highest level times four, times the factor for eight Badges")
  local order={text(b,30,b.ally.name),text(b,36,"Ethan"),text(b,35,"Ethan",tostring(fine)),text(b,38),text(b,37,"Ethan")}
  local last=0
  for i,line in ipairs(order) do
    local where=at(b,line)
    check(where>last,"line "..i.." of a loss: "..tostring(line))
    last=where
  end
  eq(last,#said,"and nothing after that")
  eq(b.player.money,1000,"the money is only taken once the player wakes up")
end

do -- the rival of Cherrygrove has something to say
  local b=losing(495)
  local words=Trainer.text(cart,495,20)
  check(words~=nil,"he has a text for it")
  check(at(b,words)>at(b,text(b,36,"Ethan")),"after the player's last one is out")
  check(at(b,words)<at(b,text(b,38)),"and before the money is gone")
  check(b.called[b.foe],"his own is called back first")
end

do -- a story can go on after a loss
  local b=duel({19,5,{TACKLE}},{16,30,{TACKLE}})
  b.trainer.id,b.losable=495,true
  b.ally.hp,b.ally.speed=1,1
  b:_act(b.moves[1],b.foe)
  rest(b)
  eq(b.result,"lost")
  eq(b.said[#b.said],Trainer.text(cart,495,20),"then his words are the last")
  eq(at(b,text(b,38)),0,"and no money is lost")
end

do -- no money, no word about it
  local b=duel({19,5,{TACKLE}},{16,30,{TACKLE}})
  b.player.money,b.ally.hp,b.ally.speed=0,1,1
  b:_act(b.moves[1],b.foe)
  rest(b)
  eq(at(b,text(b,35,"Ethan","0")),0,"nothing to pay with")
  check(at(b,text(b,37,"Ethan"))>0)
end

do -- both of the last ones are out
  for _,wild in ipairs({true,false}) do
    local b
    if wild then
      b=Battle.new(cart,player({record(74,30,{EXPLOSION})}),16,5,function() end)
      b.random=function(n) return math.ceil(n/2) end
      for _=1,50 do if b.phase=="choose" then break end b:_advance() end
    else b=duel({74,30,{EXPLOSION}},{16,5,{SPLASH}}) end
    b.ally.speed=900
    b:_act(b.moves[1],b.foe)
    rest(b)
    check(b.ally.hp==0 and b.foe.hp==0,"both are out")
    eq(b.result,"lost","a draw counts as a loss")
    eq(b.player.money,1000,"without prize money")
  end
end

-- ------- items of both sides

do
  local b=duel({19,50,{TACKLE}},{16,30,{SPLASH}})
  b.player.inventory={["17"]=2}
  b.ally.hp=10
  b:_save()
  local seen
  b._decide=function(self,mon) seen=self.ally.hp return {kind="trainerItem",user=mon,item=23} end
  b.foe.hp,b.foe.speed,b.ally.speed=5,900,1
  check(b:useItem(17,1),"a Potion")
  rest(b)
  eq(seen,10,"the trainer decides before the Potion is used")
  local who=b.trainer
  local theirs,mine=at(b,text(b,858,who.title,who.name,"Full Restore")),at(b,text(b,1206,"Potion"))
  check(mine>0 and mine<theirs,"but it works at once ("..theirs.." "..mine..")")
  eq(b.player.inventory["17"],1,"one is used")
  eq(b.ally.hp,30)
  b.ally.hp=b.ally.maxHp
  b:_save()
  eq(b:useItem(17,1),false,"at full HP it is refused")
end

T.finish()
