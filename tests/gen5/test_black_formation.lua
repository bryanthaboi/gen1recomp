-- Real cartridge records, fresh teams and battle coroutines. No save files.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Black formation skipped (set BLACK_ROM)") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Battle=require("src.core.game5.Battle")
local Formation=require("src.core.game5.battle.Formation")
local AI=require("src.core.game5.battle.TrainerAI")
local Profile=require("src.core.game5.Profile")
local field=require("src.core.game5.Field").new(cart)
local b=Battle.new(cart)
math.randomseed(481)

local function mon(id,move)
  local m=b:mon(id,100)
  m.moves={{id=move,pp=b:move(move).pp}}
  return m
end
local function player(n,move)
  local p=Profile.new()
  p.name,p.money,p.balls,p.noScene="HILBERT",0,3,true
  for i=1,n do p.party[i]=mon(501,move or 150) end
  return p
end
local function advance(...)
  for _,button in ipairs({...}) do b:press(button) end
  for _=1,200 do
    if b.mode~="message" then return end
    b:press("start")
  end
  error("Repeated battle message")
end
local function begin(p,opts,kind)
  assert(b:begin(p,kind or "trainer",opts))
  advance()
  T.eq(b.mode,"commands","first menu")
end
local function targets(id,from)
  return Formation.targets(b,from or b.allies[1],b:move(id))
end

-- Keep the far edge out of range even after the center faints.
local p=player(3)
begin(p,{trainerId=506})
local left,center,right=unpack(b.allies)
local a,m,c=unpack(b.enemies)
T.same(targets(55),{m,c,center},"the left battler reaches the two opponents in front of it")
T.same(targets(55,center),{a,m,c,left,right},"center can reach every neighbor")
T.same(targets(352),{a,m,c,center,right},"Water Pulse reaches distant lanes")
T.same(targets(297),{m,c,center},"FeatherDance is Flying but has no distance flag")
T.same(targets(314),{m,c},"Air Cutter hits adjacent enemies only")
T.same(targets(57),{m,c,center},"Surf can hit an ally")
T.same(targets(270),{center},"Helping Hand selects an ally")
T.same(targets(367),{left,center},"Acupressure includes its user")
m.hp=0
T.same(targets(55),{c,center},"empty center does not change adjacency")
m.hp=m.maxHp
advance("a","down","down")
T.eq(b.cursor,5,"Shift is available from left")
advance("up")
T.eq(b.cursor,1,"back to the move")
advance("down","a","a")
T.check(not b.canShift and b.hero==center,"center does not offer a shift")
advance("a","a","a","a","a")
T.eq(b.turn,2,"shift costs one action")
T.eq(b.lanes[left],2,"left battler moved into center")
T.eq(b.lanes[center],1,"center battler moved left")
T.eq(p.party[1],left,"save order unchanged")

-- Exercise a real spread attack and count the individual damage calls.
p=player(2)
p.party[1]=mon(503,57)
begin(p,{trainerId=18})
local pp=p.party[1].moves[1].pp
local ally=p.party[2]
advance("a","a","a")
advance("a","a","a")
T.check(ally.hp<ally.maxHp,"ally took damage")
T.eq(p.party[1].moves[1].pp,pp-1,"one PP per spread move")

-- Pairs come out together, a spread move lowers both foes' HP at once, and
-- both are said to have fainted before any Exp. Points.
p=player(2)
p.party[1]=mon(503,57)
p.party[2].moves={{id=150,pp=5}}
p.party[1].level=60
b:begin(p,"trainer",{trainerId=18})
local seen,effect={},nil
for _=1,9000 do
  if b.mode=="done" then break end
  if b.effect~=effect then
    effect=b.effect
    if effect and effect.kind~="critical" and effect.kind~="move" then seen[#seen+1]=effect.kind..(effect.targets and #effect.targets or "") end
    if effect and effect.kind=="hit" and effect.targets and #effect.targets==1 then
      T.eq(effect.target,p.party[2],"the ally is hit first")
    end
  end
  if b.mode=="message" and b.duration>0 then b:update(1/60) else b:press("a") end
end
T.same({unpack(seen,1,8)},{"challenge","enter2","enter2","hit1","hit2","faint","faint","exp"},
  "the order of a double battle")

-- Selecting the neighboring ally must not redirect to an enemy.
p=player(2)
p.party[1]=mon(501,55)
begin(p,{trainerId=18})
for _,enemy in ipairs(b.enemies) do enemy.moves={{id=150,pp=5}} end
advance("a","a","right","down","a")
advance("a","a","a")
T.check(p.party[2].hp<p.party[2].maxHp,"direct ally damage")
T.eq(b.enemies[1].hp,b.enemies[1].maxHp,"selected ally instead of foe")

-- A turn spent charging must keep the second foe selected.
p=player(2)
p.party[1]=mon(501,91)
begin(p,{trainerId=18})
local first,second=unpack(b.enemies)
for _,enemy in ipairs(b.enemies) do enemy.moves={{id=150,pp=5}} end
advance("a","a","a")
advance("a","a","a")
T.eq(b.hero,p.party[2],"Dig skips the first menu when charged")
advance("a","a","a")
T.check(first.hp==first.maxHp and second.hp==0,"Dig retained its selected lane")
T.eq(p.party[1].moves[1].pp,b:move(91).pp-1,"charging spends PP once")

-- Choice applies to player and AI alike, and ends on switching out.
p=player(3)
local lead=p.party[1]
lead.item,lead.moves[2]=220,{id=55,pp=5}
begin(p,{trainerId=18})
advance("a","a","a")
advance("a","a","a")
T.check(not b:canUse(lead,lead.moves[2]),"Choice Band locked Splash")
local selected=AI.move(b,lead,function(move) return targets(move.id,lead) end,b.opponent)
T.eq(selected,lead.moves[1],"AI respects Choice Band")
advance("right","a","a","a")
advance("a","a","a")
T.check(b.allies[1]==p.party[3] and b:canUse(lead,lead.moves[2]),"switch clears choice")

-- A faint on entry does not offer a command to the fainted replacement.
p=player(2)
begin(p,{trainerId=18})
local reserve=mon(501,150)
local last=mon(501,150)
reserve.hp=1
b.foes[3],b.foes[4]=reserve,last
b.sides[2].spikes=1
b.enemies[1].hp=0
advance("a","a","a")
advance("a","a","a")
T.eq(reserve.hp,0,"first reserve fainted on entry")
T.eq(b.enemies[1],last,"next reserve took the vacant lane")
T.eq(last.hp,last.maxHp-math.floor(last.maxHp/8),"spikes applied only once")

-- Each trainer can issue at most one item order, even with two leads.
begin(player(2),{trainerId=18})
b.opponent.items={17,17}
for _,enemy in ipairs(b.enemies) do enemy.hp=1 end
advance("a","a","a")
advance("a","a","a")
T.same(b.opponent.items,{0,17},"only one trainer order per turn")
T.check(b.enemies[1].hp>1 and b.enemies[2].hp==1,"one item recipient")

-- Wellspring Cave passes three trainer IDs to the battle.
p=player(1,129)
begin(p,{trainerId=62,secondTrainerId=63,allyTrainerId=56})
T.eq(b.allies[2],b.allyTrainer.party[1],"scripted ally")
T.eq(b.enemies[2],b.partner.party[1],"scripted second foe")
advance("a","a","a")
T.eq(b.result,"win","cave pair defeated with one player command")
T.eq(#p.party,1,"temporary partner remains outside party")

-- Only a trainer's own reserves may replace that trainer's lead.
p=player(3)
local partner=b.data:trainer(6)
partner.party[1],partner.party[2]=mon(501,150),mon(501,150)
begin(p,{trainerId=1,secondTrainerId=6,allyTrainer=partner})
local rival=b.partner.party[1]
b.opponent.party[1].hp=0
partner.party[1].hp=0
advance("a","a","a")
T.eq(b.turn,2,"partner had no player menu")
T.eq(b.enemies[1],rival,"unrelated trainer cannot borrow a reserve")
T.eq(#b.enemies,1,"vacated trainer position remains empty")
T.eq(b.lanes[rival],2,"second trainer retains the right lane")
T.eq(b.allies[2],partner.party[2],"partner's own reserve replaces fainted lead")
T.eq(#p.party,3,"partner team stays separate")
local previous=partner.party[2].moves[1].pp
advance("a","a","a")
T.eq(partner.party[2].moves[1].pp,previous-1,"AI issues a legal ally action")

-- Trainer orders consume exactly one item from the owning team.
local trainer=b.partner
trainer.items={17,23,0,0}
rival.hp,rival.status=1,4
local item=assert(AI.item(b,trainer,rival))
T.eq(item.item,23,"prefer a Full Restore for a burned lead")
local task=coroutine.create(AI.use)
local ok,used=coroutine.resume(task,b,item)
while ok and coroutine.status(task)~="dead" do ok,used=coroutine.resume(task) end
T.check(ok and used,"use trainer item")
T.check(rival.hp==rival.maxHp and rival.status==nil,"recovery and status")
T.check(trainer.items[1]==17 and trainer.items[2]==0 and not AI.use(b,item),"item consumed once")
T.eq(AI.item(b,trainer,rival),nil,"do not waste healing")

-- Dark grass uses its own seasonal table. A lone healthy Pokémon fights
-- singly, and catching in a pair waits until only one opponent remains.
local row=player(2)
row.map,row.x,row.y,row.stage="zone:331",128,357,5
T.eq(field:attribute(row,row.x,row.y),6,"dark grass")
T.eq(field:tile(row,row.x,row.y),"grass","eligible for encounters")
for season=1,4 do T.eq(b:rate(84,2,season),8,"dark grass encounter rate") end
local wild={area=84,season=1,method=2,paired=true}
begin(player(1),wild,"wild")
T.eq(b.format,0,"single available member")
local function throw()
  b.cursor=2
  b:press("a")
  require("src.core.game5.battle.BattleBag").show(b,row.balls>0 and 4 or 1)
  advance("a")
end
begin(row,wild,"wild")
T.eq(#b.enemies,2,"two wild enemies")
T.check(b.enemies[1]~=b.enemies[2],"independent wild rolls")
throw()
T.eq(row.balls,3,"no ball spent against two targets")
T.eq(b.turn,1,"blocked throw does not cost a turn")
while b.mode=="bag" do b:press("b") end
advance("down","a")
T.eq(b.result,"run","escape from wild pair")
row=player(2)
row.balls,row.inventory[1]=0,1
begin(row,wild,"wild")
local survivor=b.enemies[2]
b.enemies[1].hp=0
advance("a","a","a")
advance("a","a","a")
T.eq(b.foe,survivor,"last wild target")
throw()
T.eq(b.result,"caught","catch the survivor")
T.eq(row.party[3],survivor,"only surviving member joins")

-- An attempted Helping Hand still spends PP and locks the Choice item
-- when the user has no teammate left.
p=player(1,270)
lead=p.party[1]
lead.item,lead.moves[2]=220,{id=55,pp=5}
begin(p,{trainerId=18})
advance("a","a")
T.eq(lead.moves[1].pp,b:move(270).pp-1,"no target still costs one PP")
T.check(not b:canUse(lead,lead.moves[2]),"no target still locks Choice Band")

-- Everyone on the field has the original's HP box.
local Gauge=require("src.core.game5.battle.Gauge")
local function spots(id,n)
  begin(player(n),{trainerId=id})
  local out={}
  for _,side in ipairs({b.enemies,b.allies}) do
    for _,one in ipairs(side) do out[#out+1]=table.concat({Gauge.place(b,one,side==b.allies)},",") end
  end
  return out
end
T.same(spots(18,2),{"64,28","60,54","200,98","204,128"},"the boxes of a double battle")
T.same(spots(506,3),{"64,19","60,40","56,61","200,95","204,116","208,137"},"and of a triple battle")
T.same(spots(513,3),{"60,40","64,19","56,61","204,116","200,95","208,137"},"the front one is in the middle of a rotation battle")
b.cursor=3
b:press("a")
T.eq(b.mode,"party","POKÉMON opens with nobody in reserve")
b:press("b")
T.eq(b.mode,"commands","and leads back")
T.check(b.panel<0,"where the Ball opens again")
T.eq(Formation.prompt(b),b:msg(15,70,b.p.name),"the prompt has the player's name")
local Message=require("src.core.game5.battle.Message")
local line="ab\ncd\nef"
T.same(Message.window(line,8/60),{"ab","cd"},"two lines first")
T.same(Message.window(line,(8+91)/60),{"cd","e"},"the third moves the text up")
T.eq(Message.length(line),10+91,"and counts in the wait")
T.finish("Black formation")
