-- What surrounds the moves of a battle on screen: the rows of Balls, the
-- trainer who steps in, the box of one that fell, the weather before its
-- message, other shapes of a Pokémon, and HP as numbers.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/battle_scenes_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold battle scenes")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP battle_scenes_test (set HEARTGOLD_ROM)") return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Animation=require("src.core.game4.battle.Animation")
local Battle=require("src.core.game4.battle.Battle")
local Gauge=require("src.core.game4.battle.Gauge")
local Panels=require("src.core.game4.battle.PanelInput")
local Portrait=require("src.core.game4.battle.Portrait")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local Trainer=require("src.core.game4.battle.Trainer")
local check,eq,same=T.check,T.eq,T.same

local function flat(text) return (tostring(text or ""):gsub("%s+"," "):gsub(" $","")) end
local function said(id,values) return flat(Rules.message(cart,197,id,values,true)) end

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
-- A battle that is watched, with everything that is heard and said.
local function watched(b,p)
  b.heard,b.log={},{}
  local audio=setmetatable({effect=function(_,id) b.heard[#b.heard+1]={math.floor(b.time*30+.5),id} end,
    cryPlaying=function() return false end,fanfarePlaying=function() return false end,effectPlaying=function() return true end},
    {__index=function() return function() end end})
  local display,finish=b._display,b._finish
  b._display=function(self,text,...) self.log[#self.log+1]=flat(text) return display(self,text,...) end
  b._finish=function(self,result,text,known)
    if not known then self.log[#self.log+1]=flat(text) end
    return finish(self,result,text,known)
  end
  b.game={player=p,dualScreen=false}
  b.audio=audio
  return b
end
local function find(b,text)
  for i,line in ipairs(b.log) do if line==text then return i end end
end
local function ticks(b,n) for _=1,n do b:update(1/30) end end
local function untilTrue(b,test,most)
  for i=1,most or 9000 do
    if test(b) then return i end
    b:update(1/30)
  end
  return nil
end
local function settle(b)
  return untilTrue(b,function() return b.phase=="done" or b.phase=="choose" and not b.anim and not b.resume end)
end
local function begin(b,p,row)
  watched(b,p)
  b.random=function(n) return math.ceil(n/2) end
  for key,value in pairs(row or {}) do b[key]=value end
  b.log[1]=flat(b.message)
  b:intro()
  return b
end
local function always() return true end

-- ------- shapes

do
  local seen={}
  for form=0,3 do seen[Portrait.decode(cart,351+10000*form,false,false)]=true end
  local n=0
  for _ in pairs(seen) do n=n+1 end
  eq(n,4,"Castform has four pictures")
  check(Portrait.decode(cart,421,true,false,nil,nil,false)~=Portrait.decode(cart,10421,true,false,nil,nil,false),
    "Cherrim has two")
  check(Portrait.lift(cart,10421,false,false)~=Portrait.lift(cart,421,false,false),"of a different height")
  check(Portrait.decode(cart,351,false,false,nil,nil,true)~=Portrait.decode(cart,351,false,false,nil,nil,false),
    "and shiny ones")
  eq(Portrait.decode(cart,Portrait.of({species=351,form=9}),false,false),Portrait.decode(cart,351,false,false,nil,nil,false),
    "a number that doesn't exist is the usual one")
  local coarse=Portrait.blocks(Portrait.decode(cart,351,false,false),8)
  local even=true
  for y=0,79 do for x=0,79 do
    local at,first=(y*80+x)*4,((y-y%8)*80+x-x%8)*4
    even=even and coarse:sub(at+1,at+4)==coarse:sub(first+1,first+4)
  end end
  check(even,"the fourth step of the mosaic has blocks of eight")
end

do
  local p=player({species=351,ability=59})
  local b=begin(Battle.new(cart,p,19,5),p,{weather="sun"})
  b.ally.ability=59
  untilTrue(b,function() return b.anim and b.anim.shows end)
  eq(b.message,"","nothing is said while the sun comes out")
  check(not find(b,said(807)),"not yet")
  local sun=find
  untilTrue(b,function() return find(b,said(807)) end)
  check(sun(b,said(807)),"and then it is")
  untilTrue(b,function() return b.anim and b.anim.morph end)
  local mon,at=b.ally,#b.heard
  check(b.anim and b.anim.morph,"Castform changes")
  eq(mon.volatile.shape,1,"the rules know it already")
  eq((Animation.look(b,mon)),351,"the screen does not")
  ticks(b,16-math.floor(b.anim.frame+.5))
  same({Animation.look(b,mon)},{351,8},"it dissolves in eight steps of two ticks")
  ticks(b,2)
  same({Animation.look(b,mon)},{10351,8},"into the other one")
  ticks(b,10)
  same({Animation.look(b,mon)},{10351,3},"which takes shape")
  check(not find(b,said(721,mon.name)),"before anything is said")
  local cues={}
  for i=at,#b.heard do if b.heard[i][2]==1980 or b.heard[i][2]==1984 then cues[#cues+1]=b.heard[i][2] end end
  same(cues,{1980,1984},"with two sounds")
  settle(b)
  check(find(b,said(721,mon.name)),"then it has transformed")
  eq(b.phase,"choose","and the battle goes on")
end

-- Behind a substitute it steps out for that.
do
  local p=player({species=421})
  local b=begin(Battle.new(cart,p,19,5),p,{weather="sun"})
  b.ally.volatile.substitute=9
  untilTrue(b,function() return b.anim and b.anim.morph end)
  check(b.anim.morph.at>0 and #b.anim.shows==2,"the substitute goes first")
  untilTrue(b,function() return find(b,said(721,b.ally.name)) end)
  check(not Animation.doll(b,b.ally),"it is away for the message")
  settle(b)
  check(Animation.doll(b,b.ally),"and comes back")
end

-- Transform's pictures begin with the old looks.
do
  local p=player({species=132,moves={144}})
  local b=begin(Battle.new(cart,p,3,5),p)
  settle(b)
  b:_act(b.ally.moves[1])
  untilTrue(b,function() return b.anim and b.anim.shows end)
  eq(b.ally.species,3,"the rules have it transformed")
  eq(Animation.body(b,b.ally).species,132,"Ditto is still seen")
  untilTrue(b,function() return not b.anim end)
  eq(Animation.body(b,b.ally).species,3,"until the pictures are over")
  settle(b)
  local ui=setmetatable({text={message=function(_,_,id) return id end}},{__index=require("src.core.game4.battle.Widgets")})
  eq(ui:species(b.ally),132,"its box has its own name")
end

-- Shapes and the looks of a female are copied, and given back.
do
  local p=player({species=132,moves={144}},{})
  local b=Battle.new(cart,p,201,5)
  b.random=function(n) return math.ceil(n/2) end
  b.foe.form,b.foe.female=7,true
  Rules.attack(b.ally,b.foe,b.ally.moves[1],b.random,{battle=b,cart=cart})
  same({b.ally.species,b.ally.form,b.ally.female},{201,7,true},"Unown's letter")
  local Widgets=require("src.core.game4.battle.Widgets")
  eq(Widgets.gender(b.ally),0,"the box keeps its own sex")
end

-- ------- the rows of Balls

local FALKNER=20
do
  local p=player({},{status="poison"},{egg=true},{hp=0})
  local b=begin(Battle.trainer(cart,p,FALKNER),p)
  same(Gauge.states(b,1),{0,1,2,3,3,3},"well, ill, fallen, and no egg")
  check(b.gauges and b.gauges[1] and b.gauges[2],"both sides have one")
  local start=b.gauges[1].at
  untilTrue(b,function() return b.time>=start-1e-6 end)
  eq(Gauge.arrow(b,1),334,"the arrow begins beyond the edge")
  same({Gauge.ball(b,1,1)},{276,114,0},"the Balls wait")
  ticks(b,5+3)
  eq((Gauge.ball(b,1,1)),276-18*3,"the first one leaves after five ticks")
  eq((Gauge.ball(b,1,2)),276,"the others three ticks apart")
  eq((Gauge.ball(b,2,1)),-20+18*3,"theirs come from the left")
  ticks(b,15)
  eq((Gauge.ball(b,1,6)),156+75,"the last one has bunched up with the others")
  ticks(b,4)
  local mine,theirs={},{}
  for i=1,6 do mine[i],theirs[i]=(Gauge.ball(b,1,i)),(Gauge.ball(b,2,i)) end
  same(mine,{162,178,194,210,226,242},"and all of them spread out")
  same(theirs,{94,78,62,46,30,14},"to both sides")
  local cues={}
  for _,row in ipairs(b.heard) do if row[2]>=1809 and row[2]<=1811 then cues[#cues+1]=row[2] end end
  same({cues[1],#cues},{1809,8},"one sound for the arrows and one for each pair of Balls")
  untilTrue(b,function() return b.gauges[2].off end)
  check(b.gauges[1] and not b.gauges[1].off,"theirs goes first")
  eq(b.anim.mon,b.foe,"as their first Pokémon comes")
  ticks(b,8)
  eq(Gauge.alpha(b,2),.75,"it fades")
  eq((Gauge.ball(b,2,1)),94+12*4,"and rolls on")
  ticks(b,14)
  eq(b.gauges[2],nil,"until it is gone")
  settle(b)
  eq(b.gauges[1],nil,"and so is the player's")
end

-- In the middle of a battle there is one for the next opponent.
do
  local p=player({level=60,moves={33}})
  local b=begin(Battle.trainer(cart,p,FALKNER),p)
  settle(b)
  local fallen=b.foe
  fallen.hp=1
  b:_act(b.ally.moves[1])
  untilTrue(b,function() return fallen.hp==0 and b.fell and b.fell[fallen] end)
  check(b.fell[fallen] and flat(b.message)==said(32,fallen.name),"its box leaves with the message that it fell")
  untilTrue(b,function() return b.gauges and b.gauges[2] end)
  local g=b.gauges[2]
  same(g.states,{0,2,3,3,3,3},"the new one has taken its place in front")
  check(g.quick and not b.gauges[1],"only theirs, and in a hurry")
  eq(b.printer.visible,0,"before anything is written")
  ticks(b,8)
  eq((Gauge.ball(b,2,1)),94,"the Balls go straight to their places")
  eq((select(2,Gauge.ball(b,2,1))),50,"at the usual height")
  untilTrue(b,function() return g.off end)
  check(b.printer.done and b.anim.frame<0,"it goes after the message, before the Ball")
  ticks(b,16)
  check(b.anim.frame<=1 and b.gauges[2]==nil,"which waits for it to fade")
  -- About the last one.
  local text=flat(Trainer.text(cart,FALKNER,15))
  untilTrue(b,function() return b.visitor end)
  eq(b.anim.kind,"visit","Falkner steps in")
  eq(b:_visitorAt(),336,"from beyond the edge")
  ticks(b,23)
  check(b.visitor and b:_visitorAt()==224,"and stops in front of it")
  untilTrue(b,function() return find(b,text) end)
  check(find(b,text),"to say something about the last one")
  settle(b)
  eq(b.visitor,nil,"and leaves again")
  check(find(b,text)>find(b,said(972,{b.trainer.title,b.trainer.name,b.foe.name})),"after it has come out")
  -- About half of its HP.
  local half=flat(Trainer.text(cart,FALKNER,16))
  b.foe.hp=math.floor(b.foe.maxHp/2)
  b.foe.moves[1]=Rules.move(cart,150,b.foe.pp)
  for i=2,4 do b.foe.moves[i]=nil end
  p.party[1].moves={150}
  b:_act(Rules.move(cart,150,b.ally.pp))
  settle(b)
  check(find(b,half),"half of its HP is worth another word")
  local n=#b.log
  b:_act(Rules.move(cart,150,b.ally.pp))
  settle(b)
  local again
  for i=n+1,#b.log do again=again or b.log[i]==half or b.log[i]==text end
  check(not again,"each is said once")
  -- The end.
  b.foe.hp=1
  b:_act(b.ally.moves[1])
  untilTrue(b,function() return b.visitor end)
  eq(b.log[#b.log],said(839,{b.trainer.title,b.trainer.name}),"first it says who was defeated")
  untilTrue(b,function() return b.phase=="done" end)
  local lose=find(b,flat(Trainer.text(cart,FALKNER,1)))
  check(lose and lose<#b.log and b.visitor,"then the trainer speaks and stays for the prize")
end

-- A trainer with a single Pokémon says it at once, before the weather.
do
  local alone
  for id=1,727 do
    local ok,row=pcall(Trainer.load,cart,player({}),id)
    if not alone and ok and #row.party==1 and Trainer.text(cart,id,15) then alone=id end
  end
  if alone then
    local p=player({level=60})
    local b=begin(Battle.trainer(cart,p,alone),p,{weather="rain"})
    settle(b)
    local first,rain=find(b,flat(Trainer.text(cart,alone,15))),find(b,said(799))
    check(first and rain and first<rain,"trainer "..alone.." speaks before the rain is noticed")
  end
end

-- A question stays on the field's screen while it is answered.
do
  local p=player({level=60,moves={33}},{})
  p.settings[3]=0
  local b=begin(Battle.trainer(cart,p,FALKNER),p)
  settle(b)
  b.foe.hp=1
  b:_act(b.ally.moves[1])
  untilTrue(b,function() return b.menu=="options" end)
  check(b.asking and flat(b.message)==b.log[#b.log],"the free switch")
  b:keypressed("x")
  settle(b)
  check(not b.asking and flat(b.message)==said(921,b.ally.name),"then it is about the next command")
end

-- Roar brings one out without a row of Balls.
do
  local p=player({level=60,moves={46}})
  local b=begin(Battle.trainer(cart,p,FALKNER),p)
  settle(b)
  local shown
  local old=Gauge.show
  Gauge.show=function(...) shown=true return old(...) end
  b:_act(b.ally.moves[1])
  settle(b)
  Gauge.show=old
  check(find(b,said(605,b.foe.name)) and not shown,"not for one that was dragged out")
end

-- Who has something to say after winning steps in for that.
do
  local ROCKET=263
  local p=player({level=2,hp=1})
  local b=begin(Battle.trainer(cart,p,ROCKET),p)
  settle(b)
  b.ally.hp=0
  b.ally.fainted=nil
  b:_countOut({mon=b.ally,side=1,slot=1},function() b:_beaten() end)
  untilTrue(b,function() return b.visitor end)
  check(b.called and b.called[b.foe],"their Pokémon was called back first")
  untilTrue(b,function() return b.phase=="done" end)
  local out,words,money=find(b,said(36,"Ethan")),find(b,flat(Trainer.text(cart,ROCKET,20))),find(b,said(38))
  check(out and words and money and out<words and words<money,"between the last faint and the money")
end

-- ------- commands

do
  local p=player({},{},{hp=0})
  local b=begin(Battle.new(cart,p,19,5),p)
  settle(b)
  b.ally.volatile.trapped=true
  local panel=Panels.new(cart,p,"party",always,b)
  panel.page,panel.selected,panel.cursor,panel.mon="shift",2,1,panel.mons[2]
  panel:_select()
  same({panel.notice,panel.named},{78,b.ally},"the one that can't leave is named")
  panel.notice,panel.selected=nil,3
  panel:_select()
  same({panel.notice,panel.named==panel.mons[3]},{77,true},"one without HP")
  panel.notice,panel.selected=nil,1
  panel:_select()
  eq(panel.notice,76,"one that is out")
end

do
  local twins
  for id=1,400 do if not twins and Trainer.isDouble(cart,id) then twins=id end end
  local p=player({},{})
  local b=begin(Battle.trainer(cart,p,twins),p)
  settle(b)
  b:_select()
  eq(b.menu,"command","the commands")
  b:keypressed("escape")
  check(b.showNumbers and b.menu=="command","Start shows the HP as numbers")
  b:keypressed("escape")
  check(not b.showNumbers,"and the bars again")
  b.menu="field"
  check(b:tapField(200,90) and b.showNumbers,"as a tap on the boxes does")
  check(not b:tapField(20,90) and b.showNumbers,"but not one beside them")
  b.menu,b.cursor="moves",1
  b:keypressed("escape")
  check(b.menu=="command" and b.showNumbers,"among the moves it only goes back")
  local one=begin(Battle.new(cart,p,19,5),p)
  settle(one)
  one:_select()
  one:keypressed("escape")
  check(not one.showNumbers,"a single battle has the numbers anyway")
end

-- ------- items

do
  local Medicine=require("src.core.game4.battle.Medicine")
  local function lists(id) local l="" for i=1,4 do if Medicine.listed(cart,id,i) then l=l..i end end return l end
  same({lists(23),lists(28),lists(38),lists(4),lists(57),lists(66),lists(156),lists(50)},
    {"13","3","1","2","4","3","3",""},"which lists items are in")
  local p=player({level=60,item=218},{hp=1,status="burn"})
  p.inventory={["17"]=3,["27"]=2,["57"]=1,["55"]=1,["66"]=1,["19"]=2,["156"]=1,["28"]=1}
  local b=begin(Battle.new(cart,p,19,5),p)
  b.foe.moves={Rules.move(cart,150,b.foe.pp)}
  settle(b)
  local function use(id,index)
    b.log={}
    local ok=b:useItem(id,index)
    settle(b)
    return ok
  end
  local mon=b.ally
  mon.hp,p.party[1].hp=mon.maxHp-9,mon.maxHp-9
  b.log={}
  check(b:useItem(17,1),"a Potion")
  check(b.held and Animation.hp(b,mon)==mon.maxHp-9,"the bar waits")
  settle(b)
  same({b.log[1],b.log[2]},{said(1206,"Potion"),said(1214,{mon.name,"9"})},"what is said about it")
  check(b.log[3] and b.log[3]:find("Splash"),"before the opponent moves")
  eq(use(17,1),false,"no use at full HP")
  mon.volatile.confused=3
  local mood=p.party[1].friendship or 0
  check(use(66,1) and p.inventory["66"]==1,"a flute is never used up")
  eq(mon.volatile.confused,nil,"and ends confusion")
  eq(b.log[2],said(1212,mon.name),"which is said")
  mon.volatile.infatuated=b.foe
  eq(use(27,1),false,"a Full Heal knows nothing of love")
  mon.volatile.infatuated,mon.volatile.confused=nil,3
  check(use(27,1) and p.inventory["27"]==1,"but of confusion")
  eq(b.log[2],said(1229,mon.name),"and has words of its own")
  mon.volatile.confused=2
  check(use(156,1) and not p.inventory["156"],"a Persim Berry is eaten")
  check(use(57) and mon.stages.attack==1 and b.log[2]==said(1203,{mon.name,Rules.statName(cart,"attack")}),"X Attack")
  check((p.party[1].friendship or 0)>mood and mon.friendship==p.party[1].friendship,"makes friends")
  check(use(55) and mon.side.state.mist and b.log[2]==said(1204),"Guard Spec.")
  local Text=function(id,v) return flat(Rules.message(cart,6,id,v,true)) end
  check(use(19,2) and not p.party[2].status,"someone who isn't there")
  eq(b.log[1],Text(85,Roster.mon(cart,p.party[2]).name),"is told apart")
  -- On the screen of the party the message is there, and the turn waits.
  b.panel=Panels.new(cart,p,"party",always,b)
  b.panel.medicine,b.panel.cursor=17,2
  b.panel:_select()
  check(b.panel.rise and not b.panel.notice,"its HP are counted up first")
  b.panel:keypressed("z")
  b.panel:update(10/30)
  eq(b.panel.mons[2].hp,Roster.mon(cart,p.party[2]).hp-10,"one every frame")
  b.panel:update(1)
  check(b.panel and b.panel.notice==82 and p.party[2].hp==21,"HP for one that waits")
  local turns=b.turns
  b.panel:keypressed("z")
  settle(b)
  check(not b.panel and b.phase=="choose" and b.turns==turns,"then the turn goes on")
  mon.volatile.embargo=3
  b.panel=Panels.new(cart,p,"party",always,b)
  b.panel.medicine,b.panel.cursor,b.panel.page=17,1,"party"
  b.panel:_select()
  eq(b.panel.notice,95,"Embargo")
  b.panel:keypressed("z")
  eq(b.panel.page,"bag","back to the Bag")
end

-- In a double battle an item works before the second one gets its command.
do
  local p=player({level=30},{level=30})
  p.inventory={["17"]=2,["4"]=2}
  local twins
  for id=1,400 do if not twins and Trainer.isDouble(cart,id) then twins=id end end
  local b=begin(Battle.trainer(cart,p,twins),p)
  settle(b)
  p.party[1].hp=5 b.allies[1].hp=5
  check(b:useItem(17,1),"used")
  settle(b)
  same({b.allies[1].hp,b.commandSlot,b.turns},{25,2,0},"it has helped and nobody has moved")
  b.log={}
  check(b:useItem(4),"a Ball")
  same({b.commandSlot,p.inventory["4"]},{2,2},"isn't lost")
  untilTrue(b,function() return find(b,said(860)) end)
  eq(b.log[1],said(857,{"Ethan","Poké Ball"}),"it is thrown in the turn")
  settle(b)
end

T.finish()
