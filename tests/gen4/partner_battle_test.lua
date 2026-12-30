-- Lance beside the player against Ariana and a Grunt (script command 562), and
-- two trainers without a partner: who comes in where, who decides, who learns,
-- and how it ends.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/partner_battle_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold battles with a partner")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish() return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Battle=require("src.core.game4.battle.Battle")
local Choice=require("src.core.game4.battle.Choice")
local Opening=require("src.core.game4.battle.Opening")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local Trainer=require("src.core.game4.battle.Trainer")
local Index=require("src.core.game4.field.ops.Index")
local Many=require("tests.gen4.support.battle_run")
local eq,check=T.eq,T.check
local LANCE,ARIANA,GRUNT=675,479,499
local TACKLE,ROAR,U_TURN,FISSURE=33,46,369,90

local function record(species,level,moves)
  return {species=species,level=level,moves=moves or {TACKLE},pid=7,ability=0,
    ivs={20,20,20,20,20,20},ot="Ethan",otId=12345}
end
local function player(party)
  local p={name="Ethan",trainerId=12345,sprite=0,map=402,money=1000,party=party,box={},seen={},caught={},
    flags={},vars={},settings={1,1,0},inventory={["17"]=3},badges=6,badgeSet={}}
  for i=0,5 do p.badgeSet[tostring(i)]=true end
  Roster.prepare(cart,p)
  return p
end

-- What the battle prints, without the line ends.
local function flat(text) return (text or ""):gsub("[\r\n\f]+"," "):gsub(" $","") end
local function said(id,values) return flat(Rules.message(cart,197,id,values,true)) end
local function watch(b)
  b.log={}
  local display,finish=b._display,b._finish
  b._display=function(self,text,...)
    self.log[#self.log+1]=flat(text)
    self.poses=self.poses or {}
    self.poses[flat(text)]=self.trainerPose or self.visitor and self.visitor.who
    if self.see then self.see(self) end
    return display(self,text,...)
  end
  b._finish=function(self,result,text)
    self.log[#self.log+1]=flat(text)
    return finish(self,result,text)
  end
end
local function heard(b,text)
  for i,line in ipairs(b.log) do if line==text then return i end end
end

-- Whoever stands in a place belongs to the one who decides for it.
local function owners(b)
  for slot=1,2 do
    local index=b.enemySlots[slot]
    if b.trainer.owner[index]~=slot or b.trainer.party[index]~=b.foes[slot] then return false end
  end
  if b.partner and (b.partner.party[b.activeSlots[2]-6]~=b.allies[2] or b:recordAt(1,2)) then return false end
  return not b.partner or b.ally==b.allies[1]
end

local function start(party,opts)
  opts=opts or {}
  local p=player(party)
  local ended={}
  local second=opts.alone and GRUNT or {trainer=GRUNT,partner=LANCE,beside=true}
  local b=Battle.trainer(cart,p,ARIANA,function(result) ended[#ended+1]=result end,second)
  b.random=opts.random or function(low,high) if not low then return .5 end return high and low or 1 end
  b.ordered=true
  local first=flat(b.message)
  watch(b)
  b.see=function(self) self.ordered=self.ordered and owners(self) end
  b.log[1],b.poses=first,{[first]=b.trainerPose}
  return b,p,ended
end
local function rest(b)
  for _=1,400 do
    if b.phase=="choose" or b.phase=="done" then return b.phase end
    b:update(2)
  end
  error("The battle stalled at "..tostring(b.message))
end
local function weak(mon) mon.hp=1 end
local function use(mon,...)
  mon.moves={}
  for _,id in ipairs({...}) do mon.moves[#mon.moves+1]=Rules.move(cart,id,mon.pp) end
end
local function attack(b,slot)
  b:_act(b.moves[1],b.foes[slot])
  return rest(b)
end
-- They only stand there.
local function idle(b) for _,mon in ipairs(b.trainer.party) do use(mon,150) end end
local function strong(b) for _,mon in ipairs(b.allies) do mon.attack,mon.speed,mon.maxHp,mon.hp=999,500,500,500 end end

-- ------- the opening

do
  local b,p=start({record(156,30),record(16,20)})
  eq(rest(b),"choose","the player is asked first")
  local one,two,lance=b.trainer,b.trainer.partnerTrainer,b.partner
  eq(#b.trainer.party,5,"three of Ariana's and two of the Grunt's")
  T.same(b.trainer.owner,{1,2,1,1,2},"and whose they are")
  eq(b.foes[1].name..b.foes[2].name,"ARBOKDROWZEE","each sends out the first")
  eq(b.allies[2].name..b.allies[2].level,"DRAGONITE40","Lance has the second place")
  eq(b:controls(1,1)..b:controls(1,2),"playerpartner","and decides for it")
  eq(b.commandSlot,1,"the player only for the first")
  eq(b.ally,b.allies[1],"the menus are about the player's own")
  local at=0
  for _,line in ipairs({
    {992,{one.title,one.name,two.title,two.name}},
    {991,{one.title,one.name,b.foes[1].name,two.title,two.name,b.foes[2].name}},
    {993,{lance.title,lance.name,b.allies[2].name,b.allies[1].name}}}) do
    local text=Rules.message(cart,197,line[1],line[2],true)
    for page in text:gmatch("[^\r\f]+") do
      at=at+1
      eq(b.log[at],flat(page),"message "..line[1].." in its order")
    end
  end
  for _,mon in ipairs({b.allies[2],b.allies[1]}) do -- the faster one first
    at=at+1
    local foe=b.foes[1]
    eq(b.log[at],flat(b:_line({id=662,of={foe,mon},names={foe.name,Rules.message(cart,720,22),mon.name,Rules.statName(cart,"attack")}})
      or ""),"Arbok's Intimidate")
  end
  eq(#b.log,at,"and nothing else")
  check(b.poses[b.log[3]]==true,"the trainers stand there while the first is named")
  check(p.seen["149"] and p.seen["24"] and p.seen["96"],"everyone out is in the Pokédex")
  check(not p.caught["149"],"but nobody is caught")
  eq(b.trainer.prize,Trainer.load(cart,p,ARIANA).prize+Trainer.load(cart,p,GRUNT).prize,"the prize is the sum")
end

-- ------- won

do
  local b,p,ended=start({record(156,40),record(16,20),record(19,20)})
  rest(b)
  idle(b) strong(b)
  use(b.allies[2],150)
  local before={}
  for i,r in ipairs(p.party) do before[i]=r.experience end
  local order={}
  b.see=function(self)
    self.ordered=self.ordered and owners(self)
    local key=(self.foes[1].hp>0 and self.foes[1].name or "-").."/"..(self.foes[2].hp>0 and self.foes[2].name or "-")
    if order[#order]~=key then order[#order+1]=key end
  end
  -- The Grunt's two first. Nobody of Ariana's may take his place.
  for _,slot in ipairs({2,2,1,1,1}) do
    if b.phase~="choose" then break end
    weak(b.foes[slot])
    attack(b,slot)
    while b.panel do b.panel:keypressed("x") rest(b) end
  end
  for _=1,20 do if b.phase=="choose" then b:keypressed("z") rest(b) end end
  T.same(order,{"ARBOK/-","ARBOK/GRIMER","ARBOK/-","-/-","GLOOM/-","-/-","MURKROW/-","-/-"},
    "an empty place stays empty when its trainer has nobody left")
  check(b.ordered,"everyone keeps to their own place")
  eq(ended[1],"won","the player wins")
  check(p.party[1].experience>before[1],"the player's Pokémon gets EXP")
  eq(p.party[2].experience,before[2],"one that stayed behind gets none")
  eq(p.money,1000+2160+800,"the money of both")
  local one,two=b.trainer,b.trainer.partnerTrainer
  local names=Rules.message(cart,197,953,{one.title,one.name,two.title,two.name},true)
  local beaten=heard(b,flat(names:match("^(.-)\f")))
  check(beaten and b.log[beaten+1]==flat(names:match("\f(.*)$")),"both are named")
  local first,second=flat(Trainer.text(cart,ARIANA,1)),flat(Trainer.text(cart,GRUNT,1))
  local shown
  for text,pose in pairs(b.poses) do if text~="" and first:sub(1,#text)==text and pose==1 then shown=true end end
  check(shown,"Ariana comes back for what she says")
  eq(b.poses[second],2,"then the Grunt")
  check(heard(b,second)>beaten,"after the result")
  for i=1,3 do check(p.party[i].species~=149,"Lance keeps his Dragonite") end
end

-- What Lance's Pokémon knock out is shared by the player's alone.
do
  local b,p=start({record(156,20)})
  rest(b)
  idle(b) strong(b)
  use(b.allies[1],150)
  b.moves=b.ally.moves
  use(b.allies[2],TACKLE)
  weak(b.foes[1]) weak(b.foes[2])
  local before=p.party[1].experience
  attack(b,1)
  check(b.foes[1].hp>0 and b.foes[1].name=="GLOOM" or b.foes[2].name=="GRIMER","Lance knocks one out")
  check(p.party[1].experience>before,"and the player's gets the EXP")
  local gone=b.foes[1].name=="GLOOM" and b.trainer.party[1] or b.trainer.party[2]
  eq(p.party[1].experience-before,math.floor(math.floor(gone.yield*gone.level/7)*3/2),"all of it")
  eq(b.allies[2].level,40,"Lance's stays as it is")
end

-- ------- lost

do
  local b,p,ended=start({record(156,20),record(16,20)})
  rest(b)
  idle(b)
  for _,foe in ipairs(b.foes) do foe.speed,foe.attack=900,999 use(foe,TACKLE) end
  use(b.allies[2],150)
  b.allies[2].speed=1
  for _,r in ipairs(p.party) do r.hp=1 end
  weak(b.allies[1])
  -- Everyone aims at the player's.
  b.random=function(low,high) if not low then return .5 end return high and low or 1 end
  attack(b,1)
  check(b.panel and b.replaceSlot==1,"the player picks a replacement")
  check(b:switch(2,true),"the second one comes in")
  rest(b)
  weak(b.allies[1])
  attack(b,1)
  for _=1,20 do if b.phase~="done" then b:update(2) end end
  eq(ended[1],"lost","lost when the player's own are out")
  check(b.allies[2].hp>0,"though Lance's still stands")
end

-- ------- Lance is out of Pokémon

do
  local b,_,ended=start({record(156,60)})
  rest(b)
  idle(b) strong(b)
  weak(b.allies[2])
  b.allies[2].speed=1
  use(b.foes[2],TACKLE)
  b.random=function(low,high) if not low then return .5 end return high and low or low==2 and 2 or 1 end
  attack(b,1)
  eq(b.allies[2].hp,0,"his only one has fainted")
  check(heard(b,said(30,{b.allies[2].name})),"which is said as of one's own")
  eq(b.phase,"choose","the battle goes on")
  check(not b.panel,"the player isn't asked for someone in his place")
  eq(b.commandSlot,1)
  attack(b,1)
  check(b.turns==2 and not ended[1],"and on")
  check(b.ordered,"everyone keeps to their own place")
end

-- A partner with more than one, Silver's in the Dragon's Den.
local function silver(party)
  local p=player(party)
  p.rivalName="Silver"
  local b=Battle.trainer(cart,p,733,function() end,{trainer=734,partner=735,beside=true})
  b.random=function(low,high) if not low then return .5 end return high and low or 1 end
  b.ordered=true
  watch(b)
  b.see=function(self) self.ordered=self.ordered and owners(self) end
  rest(b)
  idle(b)
  use(b.allies[1],150)
  b.moves=b.ally.moves
  for _,mon in ipairs(b.partner.party) do use(mon,150) end
  return b,p
end
do
  local b,p=silver({record(157,60),record(16,60)})
  eq(b.partner.name..#b.partner.party,"Silver3","the rival and his three")
  weak(b.allies[2])
  b.allies[2].speed=1
  use(b.foes[1],TACKLE)
  local roll=2
  b.random=function(low,high) if not low then return .5 end if high then return low end return low==2 and roll or 1 end
  attack(b,1)
  eq(b.allies[2],b.partner.party[2],"his next one takes the place at the end of the turn")
  eq(b.activeSlots[2],8,"counted after the player's own")
  check(heard(b,said(979,{b.allies[2].name})),"with the words for the player's side")
  check(p.seen["169"],"and it is seen")
  check(not b.panel and b.phase=="choose","nobody is asked")
  check(b:recordAt(1,2)==nil and b.ordered,"no record of the player's is behind it")

  -- Roar takes another of his, never one of the player's.
  use(b.foes[1],ROAR)
  b.allies[2].speed=1
  attack(b,1)
  eq(b.allies[2],b.partner.party[3],"Roar brings his last one")
  check(b.partner.party[2].hp>0,"the other one can return")
  eq(b.allies[1].species,157,"the player's stays")

  -- U-turn does the same without a panel.
  use(b.foes[1],150)
  use(b.allies[2],U_TURN)
  attack(b,1)
  eq(b.allies[2],b.partner.party[2],"U-turn calls the next one")
  check(heard(b,said(1067,{b.partner.party[3].name,"Silver"})),"back to its own trainer")
  check(not b.panel,"without asking the player")
  check(b.ordered,"everyone keeps to their own place")
end

-- The opponents carry Full Restores, but nobody uses items beside a partner.
do
  local b=silver({record(157,60)})
  b.foes[1].hp,b.foes[2].hp=5,5
  attack(b,1)
  check(b.foes[1].hp==5 and b.foes[2].hp==5,"no items for the opponents")
  T.same(Trainer.load(cart,b.player,733).items,{23,23},"though they own some")
end

-- ------- two trainers without a partner

do
  local b,p=start({record(156,40),record(16,40)},{alone=true})
  rest(b)
  eq(b:controls(1,2),"player","the player has both places")
  eq(b.partner,nil)
  local one,two=b.trainer,b.trainer.partnerTrainer
  check(heard(b,said(972,{one.title,one.name,b.foes[1].name})),"each sends out one")
  check(heard(b,said(972,{two.title,two.name,b.foes[2].name})),"with their names")
  check(heard(b,said(978,{b.allies[1].name,b.allies[2].name})),"the player's two together")
  idle(b)
  for _,ally in ipairs(b.allies) do use(ally,150) end
  b.moves=b.ally.moves
  -- Roar only finds the Grunt's own.
  b.trainer.items={23}
  use(b.allies[1],ROAR)
  b.moves=b.ally.moves
  for _=1,3 do
    b:_act(b.moves[1],b.foes[2])
    b:_act(b.moves[1],b.foes[2])
    rest(b)
    check(b.trainer.owner[b.enemySlots[2]]==2 and b.foes[2]==b.trainer.party[b.enemySlots[2]],
      "Roar brings one of the Grunt's")
  end
  -- The first trainer's items are not for the second one's.
  b.foes[2].hp=1
  b:_act(b.moves[1],b.foes[1])
  b:_act(b.moves[1],b.foes[1])
  rest(b)
  eq(b.foes[2].hp,1,"the Grunt has no items")
  eq(#b.trainer.items,1,"and doesn't take Ariana's")
  eq(p.money,1000)
end

-- Both of a trainer's knocked out at once, with only one of them left behind.
do
  local b=start({record(156,60),record(16,60)},{alone=true})
  rest(b)
  idle(b) strong(b)
  b.trainer.party[5].hp=0
  weak(b.foes[1]) weak(b.foes[2])
  b:_act(b.moves[1],b.foes[1])
  b:_act(b.moves[1],b.foes[2])
  for _=1,20 do if b.phase=="choose" and b.panel then b.panel:keypressed("x") end rest(b) if not b.panel then break end end
  eq(b.foes[1].name,"GLOOM","Ariana's next one is in her place")
  check(b.foes[2].hp==0,"the Grunt's stays empty")
  eq(b.phase,"choose","and the battle goes on")
end

-- ------- many of them, with anyone and any choice

for _,kind in ipairs({"partner","double"}) do
  local fights,strays,won,lost,later=0,nil,0,0,0
  for seed=1,40 do
    local lines=Many.play(cart,kind,seed,function(b)
      if not b.trainer.owner then return end
      fights=fights+1
      local advance=b._advance
      b._advance=function(self)
        if not owners(self) then strays=strays or seed end
        if self.partner and self.activeSlots[2]>7 then self.changed=true end
        return advance(self)
      end
    end)
    check(not lines.failed,kind.." battle "..seed.." plays to its end: "..tostring(lines.failed))
    local b=lines.battle
    if b and kind=="partner" then
      if b.result=="won" then won=won+1 elseif b.result=="lost" then lost=lost+1 end
      if b.changed then later=later+1 end
      if b.result=="lost" then check(not Roster.first(b.player),"lost without any left") end
    end
  end
  eq(strays,nil,"nobody stands in someone else's place, "..kind)
  check(fights>20,"enough of them have two trainers")
  if kind=="partner" then check(won>5 and lost>5 and later>5,"won, lost, and with replacements: "..won.." "..lost.." "..later) end
end

-- ------- the script command

do
  local entry=Index.ops[562]
  check(entry and entry[1]=="MultiBattle" and entry[2]=="hhhb","562 is known")
  for _,result in ipairs({"won","lost"}) do
    local resumed,hurt=0,record(156,20)
    local p=player({hurt})
    hurt.hp=3
    p.flags["2401"]=true
    local s={cart=cart,flush=function(self) self.flushed=true end,get=function(_,v) return v==0x4000 and LANCE or v end,
      game={player=p,events={resume=function() resumed=resumed+1 end}}}
    local co=coroutine.create(entry.run)
    local ok,kind,id,with=coroutine.resume(co,s,0x4000,ARIANA,GRUNT,1)
    check(ok and s.flushed and kind=="trainer","it asks for a trainer battle")
    T.same({id,with.trainer,with.partner,with.beside},{ARIANA,GRUNT,LANCE,true},"with everyone in it")
    check(coroutine.resume(co,result) and coroutine.status(co)=="dead","and goes on after it")
    eq(s.won,result=="won","220 can tell how it ended")
    eq(resumed,result=="won" and 1 or 0,"the field comes back only after a win")
    eq(hurt.hp==hurt.maxHp,result=="won","someone who travels along heals the party")
  end
end

-- Heal Bell cures the team of whoever uses it, and everybody on its side of
-- the field.
do
  local function ring(user)
    local b,p=start({record(156,30),record(16,20)})
    rest(b)
    for _,mon in ipairs({b.allies[1],b.allies[2]}) do mon.status="burn" end
    p.party[1].status,p.party[2].status="burn","poison"
    b.partner.party[2]={status="poison"} -- Lance brings only one
    for _,mon in ipairs(b.trainer.party) do mon.status="burn" end
    Rules.attack(user(b),user(b),Rules.move(cart,215,user(b).pp),function(n) return n end,{cart=cart,battle=b})
    local theirs={}
    for i,mon in ipairs(b.trainer.party) do theirs[i]=mon.status or "-" end
    return {b.allies[1].status or "-",b.allies[2].status or "-",p.party[2].status or "-",b.partner.party[2].status or "-"},theirs
  end
  local fire={"burn","burn","burn","burn","burn"}
  local ours,theirs=ring(function(b) return b.allies[1] end)
  T.same({ours,theirs},{{"-","-","-","poison"},fire},"the player's")
  ours=ring(function(b) return b.allies[2] end)
  T.same(ours,{"-","-","poison","-"},"the partner's")
  ours,theirs=ring(function(b) return b.foes[1] end)
  T.same({ours,theirs},{{"burn","burn","poison","poison"},{"-","-","-","-","burn"}},"and each of two trainers their own")
end

-- ------- the pictures of the opening

do
  eq(Opening.back(123)..Opening.back(23)..Opening.back(0)..Opening.back(1),"3201","the backs of Lance, the rival and the two heroes")
  local b=start({record(156,30)})
  b.animated=true
  b.audio={effect=function() end,cry=function() end}
  b.followerSlot=1
  b.trainerPose=true
  Opening.send(b,b.foes)
  local a=b.anim
  eq(#a.parts,2,"both opposing Balls at once")
  eq(a.parts[2].delay,0,"each from its own trainer")
  check(a.parts[1].behind and a.parts[2].behind,"as they walk off")
  check(a.parts[1].toX==216 and a.parts[2].toX==176,"to their places")
  check(a.length>=a.parts[1].length and a.length>=a.parts[2].length,"until both are done")
  check(#a.sounds>=4,"with all their sounds")
  b.anim=nil
  Opening.send(b,b.allies)
  a=b.anim
  check(a.parts[1].ticks and a.parts[2].ticks,"the follower and Lance's Dragonite walk in")
  b.anim,b.followerSlot=nil,nil
  Opening.send(b,b.allies)
  a=b.anim
  check(a.parts[1].thrown and a.parts[1].handX==-24 and a.parts[1].toX==40,"without one the player throws from his place")
  check(a.parts[2].ticks,"Lance's walks all the same")
end
T.finish()
