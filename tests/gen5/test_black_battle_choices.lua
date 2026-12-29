-- The questions and target pages of a battle, overlay 94.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black battle choices skipped (set BLACK_ROM)")
  return
end
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local b=require("src.core.game5.Battle").new(cart)
b.data.game={battle=b}
b.game=b.data.game
local p
local function team(...)
  p={name="Test",stage=0,gender="boy",seen={},caught={},party={},inventory={},balls=0,potions=0,money=0}
  for i,row in ipairs({...}) do
    local mon=b:mon(row[1],row[2],31)
    mon.moves={}
    for k=3,#row do mon.moves[k-2]={id=row[k],pp=b:move(row[k]).pp} end
    p.party[i]=mon
  end
end
local function settle()
  for _=1,300 do
    if b.mode~="message" then return end
    b:press("start")
  end
  error("the battle did not return to a choice")
end
local function press(...) for _,key in ipairs({...}) do b:press(key) settle() end end
local function trainer(id)
  assert(b:begin(p,"trainer",{trainerId=id}))
  settle()
end

-- Shift style.
team({497,100,33},{501,50,33})
trainer(1)
b.foes[2]=b.foes[2] or b:mon(504,3)
local second=b.foes[2]
press("a","a")
T.eq(b.mode,"ask","the next Pokémon is announced")
T.check(b.question:find(b:label(second),1,true),"with its name")
T.eq(b.picks[1].label,b:msg(16,6),"switch first")
press("a")
T.eq(b.mode,"party","switching opens the party")
b.cursor=2
press("a","a")
T.check(b.hero==p.party[2] and b.foe==second and second.hp==second.maxHp,"both sides change")
T.eq(b.turn,2,"and no turn is lost")
team({497,100,33},{501,50,33})
p.setStyle=true
trainer(1)
b.foes[2]=b.foes[2] or b:mon(504,3)
press("a","a")
T.eq(b.mode,"commands","Set style never asks")

-- Four moves known.
team({495,15,33,43,150,45})
local hero=p.party[1]
hero.exp=b.data:personal(495).exp[16]-1
for _,row in ipairs(b.data:personal(495).learn) do if row.level==16 then second=row.id end end
assert(b:begin(p,"wild",{species=504,level=9}))
settle()
b.foe.hp=1
press("a","a")
T.eq(b.mode,"ask","a full set of moves raises a question")
press("b")
T.check(b.question:find("Give up",1,true),"no leads to giving up")
press("b")
T.check(b.question:find("Should",1,true),"which leads back")
press("a")
T.eq(b.mode,"learn","yes opens the moves")
b.cursor=1
press("a","a")
T.eq(hero.moves[1].id,second,"the old move makes way")

-- After a faint in the wild the line stays up over the question.
team({501,50,150},{506,50,150})
assert(b:begin(p,"wild",{species=504,level=2}))
settle()
b.hero.hp=0
press("a","a")
T.eq(b.mode,"ask","a wild battle asks before the next Pokémon")
T.check(type(b.question)=="string" and b.question:find("fainted",1,true),"the question has its text")
press("a")
T.eq(b.mode,"party","yes opens the party")

-- A move that reaches everyone is shown before it is used.
team({501,50,57},{506,50,150})
trainer(18)
press("a","a")
T.check(b.mode=="target" and b.whole and #b.picks==3,"Surf marks both opponents and the ally")
press("right","b")
T.eq(b.mode,"commands","and can still be taken back")

-- Rotation.
team({501,50,150},{506,50,150},{504,50,150})
local one,two,three=unpack(p.party)
trainer(513)
b:press("a")
T.check(b.canTurn[2] and b.canTurn[3],"both ways are open")
b.cursor=6
b:press("a")
T.check(b.hero==three and not b.canTurn[3] and b.canTurn[2],"one turn, then only back")
b.cursor=5
b:press("a")
T.check(b.hero==one and b.allies[2]==two and b.lanes[three]==3,"everyone back in place")
b.cursor=5
b:press("a")
b:press("a")
T.check(b.allies[1]==two and b.lanes[two]==1 and b.lanes[one]==3,"the circle moves on")
T.finish("Black battle choices")
