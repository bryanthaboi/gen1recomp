-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/move_services_test.lua
-- The Move Deleter, the Move Maniac and the tutors of Blackthorn, with their
-- real scripts, and the two screens they open.
local T=require("tests.harness").suite("HeartGold move services")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Maps=require("src.core.game4.Maps")
local EAST,TUTORS=290,291
for _,id in ipairs({EAST,TUTORS}) do Maps[id]=Maps.all[id] end
local ForgetMove=require("src.core.game4.ForgetMove")
local Index=require("src.core.game4.field.ops.Index")
local Relearner=require("src.core.game4.MoveRelearner")
local Run=require("tests.gen4.support.field_run")
local drive=require("tests.gen4.support.move_screens")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq,same=T.check,T.eq,T.same
local CUT,EMBER,FLAMETHROWER,DRACO,SCALE=15,52,53,434,93
local MET=0x15E

-- A party in Blackthorn. Every member starts from species, level and moves.
local function start(...)
  local p=goldenrod(0,155)
  p.party={}
  for i,m in ipairs({...}) do
    p.party[i]={species=m[1],level=m[2],moves=m[3],pp={},friendship=m[4],egg=m.egg,ppUps=m.ppUps,
      nickname=m.nickname,evs=m.evs}
  end
  p.party[1].isStarter=true
  return Run.new(cart,p)
end
local function saved(r,what)
  local ok,why=require("src.core.game4.SaveCheck").check(cart,r.p,r.w)
  check(ok,what..": "..tostring(why))
  check(ok and r:continue(),what.." is kept")
end
local function heard(r,from) return r.sounds[from]==true end

-- 1. What can be remembered.
do
  local typhlosion={species=157,level=36,moves={33,43,52,98}}
  local list=Relearner.moves(cart,typhlosion)
  local seen={[33]=true,[43]=true,[52]=true,[98]=true}
  for _,id in ipairs(list) do check(not seen[id],"move "..id.." is offered once and only if forgotten");seen[id]=true end
  check(#list>2,"more than the last four levels' moves")
  typhlosion.level=1
  local early=Relearner.moves(cart,typhlosion)
  check(#early<#list,"no move of a later level")
  for i,id in ipairs(early) do eq(id,list[i],"in the order they are learned") end
end

-- 2. The commands by themselves.
do
  local r=start({149,60,{57,EMBER,200},nil,evs={255,6,0,0,1,2},ppUps={["52"]=2}},{155,9,{33}},{16,1,{33},egg=true})
  local s,VAR,TO=r.s or {},0x8004,0x800C
  s=setmetatable({p=r.p,game=r.game,cart=cart,bank=635,buffers={},
    set=function(_,k,v) r.p.vars[tostring(k)]=v==true and 1 or v==false and 0 or v end,
    get=function(_,v) return v>=0x4000 and (r.p.vars[tostring(v)] or 0) or v end,flush=function() end},{})
  local function run(op,...) Index.ops[op].run(s,...);return r:var(TO) end
  r.p.vars[tostring(VAR)]=0
  eq(run(483,TO,VAR),264,"every effort value counts")
  r.p.vars[tostring(VAR)]=1
  eq(run(483,TO,VAR),0,"none without a battle")
  Index.ops[497].run(s,0x8005,TO,0)
  same({r:var(0x8005),r:var(TO)},{16,2},"Dragon and Flying")
  Index.ops[497].run(s,0x8005,TO,1)
  same({r:var(0x8005),r:var(TO)},{10,10},"a single type twice")
  eq(run(466,TO,0),1,"a grown Dragonite has more")
  eq(run(466,TO,1),1,"and so does a young Cyndaquil")
  s.forget=nil
  eq(run(395,TO),255,"no move was chosen")
  s.forget=2
  eq(run(395,TO),1,"the second move")
  eq(run(469,TO),255,"nothing learned")
  local mon=r.p.party[1]
  mon.pp={["57"]=3,["52"]=4,["200"]=5}
  Index.ops[397].run(s,0,1)
  same(mon.moves,{57,200},"the moves after it close up")
  same(mon.pp,{["57"]=3,["200"]=5},"with their PP")
  check(mon.ppUps["52"]==nil,"its PP Ups are gone")
end

-- 3. The screen to forget with, by buttons and by touch.
do
  local r=start({157,55,{57,EMBER,98}})
  local game,mon=r.game,r.p.party[1]
  local result
  local function open(move) result=nil;return ForgetMove.new(game,mon,move,function(v) result=v or "none" end) end
  drive(open(),{"z","z"});eq(result,1,"without a move to learn even Surf can go")
  drive(open(),{"up","z","z"});eq(result,3,"up from the first is the last that is there")
  drive(open(),{"down","z","x","down","z","z"});eq(result,3,"B takes the choice back")
  drive(open(),{"x"});eq(result,"none","B leaves")
  drive(open(),{{220,176}});eq(result,"none","and so does Cancel")
  drive(open(),{{60,50},{60,160}});eq(result,2,"a touched move is asked about at once")
  local menu=open()
  drive(menu,{{60,110},{60,160},{250,100}})
  check(result==nil and menu.slot==1,"there is no fourth move and nothing to learn")
  menu=open(98)
  drive(menu,{"z"})
  check(menu.refused and not menu.confirm,"Surf stays when another move is to come")
  drive(menu,{"up"});check(menu.slot==5 and not menu.refused,"the new move comes after the last")
  drive(menu,{"z"});eq(result,"none","choosing it keeps them all")
  menu=open(98)
  drive(menu,{{60,160},{60,20}})
  check(menu.slot==1 and menu.refused and result==nil,"touch selects the new move and is refused Surf too")
end

-- 4. The list of what to teach.
do
  local r=start({157,55,{EMBER,98}})
  local game,mon=r.game,r.p.party[1]
  local result
  local function open(move) result=nil;return Relearner.new(game,mon,move,function(v) result=v end) end
  local menu=open()
  local n=#menu.list
  check(n>5,"a long list")
  drive(menu,{"down","down","down"});same({menu.row,menu.scroll},{4,0},"down to the fourth row")
  drive(menu,{"down"});same({menu.row,menu.scroll},{4,1},"then the list goes on")
  eq(menu.info,menu.list[5],"and shows that move")
  local more={}
  for i=1,n-5 do more[i]="down" end
  drive(menu,more)
  eq(menu.scroll,n-4,"to its end")
  drive(menu,{"down"});check(menu.at==7 and not menu.info,"RETURN is below it")
  drive(menu,{"up"});check(menu.at==4 and menu.info==menu.list[n],"and back up")
  drive(menu,{{60,170}});eq(menu.scroll,n-5,"an arrow scrolls back")
  drive(menu,{{10,170},{10,170}});eq(menu.scroll,n-4,"or on, as far as it goes")
  check(not menu.active,"nothing to teach yet")
  drive(menu,{{150,175}});check(not menu.text,"TEACH has to be lit")
  drive(menu,{{60,40}});check(menu.active and menu.row==1,"a touched move lights it")
  local id=menu:move()
  drive(menu,{{150,175},"x"});check(result==nil and #mon.moves==2 and menu.active,"No goes back to the list")
  drive(menu,{"z","z","z"})
  check(result==0 and mon.moves[3]==id,"a free slot is used without asking more")
  drive(open(),{"x","x"});eq(result,nil,"No to giving up")
  drive(open(),{"x","z"});eq(result,255,"Yes to giving up")
  drive(open(),{{220,180},{230,90}});eq(result,255,"the same by touch")
  menu=open(DRACO)
  drive(menu,{{60,80}});check(not menu.active and not menu.info,"a tutor has one row only")
  drive(menu,{{60,40},{150,175},{230,120},"down","down"})
  same({menu.row,menu.at},{3,3},"empty rows can still be walked")
end

-- 5. Four moves already.
do
  local r=start({157,55,{CUT,EMBER,98,29},ppUps={["52"]=3},nickname="Blaze"})
  local game,mon=r.game,r.p.party[1]
  mon.pp={["15"]=1,["52"]=2,["98"]=3,["29"]=4}
  local result
  local function open(move) result=nil;return Relearner.new(game,mon,move,function(v) result=v end) end
  local texts={}
  local function look(m) if m.text then texts[#texts+1]=m.text end end
  local menu=open(FLAMETHROWER)
  -- "Four moves already", make room, keep them all, don't stop, make room, Cut
  -- stays, Ember goes, no, Ember goes, yes.
  drive(menu,{"z","z","z","z"},look)
  eq(#texts,3,"three pages before the question")
  check(menu.child~=nil,"Yes opens the summary")
  drive(menu,{"x"});check(not menu.child and menu.text:find("^Stop"),"none chosen: stop trying?")
  drive(menu,{"x"});check(menu.text:find("is trying to learn"),"No tells it all again")
  drive(menu,{"z","z","z","z"});check(menu.child and menu.child.refused,"not Cut")
  drive(menu,{"down","z","z"})
  check(menu.text:find("is the move that\nyou want forgotten"),"sure?")
  drive(menu,{"x"});check(menu.child~=nil and #mon.moves==4,"No goes back to the summary")
  drive(menu,{"down","z","z","z"})
  check(menu.text:find("Poof!") and heard(r,1510),"poof")
  drive(menu,{"z"});check(menu.text=="Blaze forgot\nEmber.","what was forgotten")
  same(mon.moves,{CUT,EMBER,98,29},"though not before the end")
  drive(menu,{"z","z"});check(menu.text=="Blaze learned\nFlamethrower.","what was learned")
  drive(menu,{"z"})
  eq(result,0,"learned")
  same(mon.moves,{CUT,FLAMETHROWER,98,29},"in its place")
  same(mon.pp,{["15"]=1,["53"]=15,["98"]=3,["29"]=4},"with full PP")
  check(mon.ppUps["52"]==nil,"and without the old PP Ups")
  menu=open(DRACO)
  drive(menu,{"z","z","z","x","z"})
  check(menu.text:find("did not learn") and result==nil,"stopped")
  drive(menu,{"z"});eq(result,255,"and gone")
  check(#mon.moves==4 and mon.moves[4]==29,"nothing changed")
end

-- The party screen takes the member next, the others take keys.
local function answer(r,members,screens)
  r.opened,r.choices={},0
  r.menu=function(run,menu)
    if not menu.thread then
      local pick=table.remove(members,1)
      if pick then menu.cursor=pick;return menu:keypressed("z") end
      return menu:keypressed("x")
    end
    run.opened[#run.opened+1]=menu
    drive(menu,table.remove(screens,1) or {"x","z"})
  end
end
local function said(r,id) return r.messages["635/"..id]~=nil end
local function visit(r,x,members,screens,no)
  answer(r,members,screens or {})
  r.messages,r.refuse={},{}
  if no then r.refuse[no]=true end
  r.game.menu=nil
  return r:go(TUTORS,x[1],x[2],x[3])
end
local deleter,maniac,wilma,elder={1,5,"up"},{3,5,"up"},{5,6,"up"},{8,6,"up"}

-- 6. The Move Deleter.
do
  local r=start({158,30,{57,43,33}},{10,5,{33}},{16,1,{33},egg=true})
  visit(r,deleter,{3,2,1},{{"z","z"}})
  check(said(r,5) and said(r,4),"no Egg and nobody with a single move")
  check(said(r,7) and said(r,8),"asked and done")
  same(r.p.party[1].moves,{43,33},"Surf is gone")
  check(r.game.shade==nil and not r.game.menu,"back in the light")
  visit(r,deleter,{1},{{"x"}})
  check(said(r,3) and not said(r,8) and #r.p.party[1].moves==2,"leaving the summary asks for another, then ends")
  saved(r,"the party")
end

-- 7. The Move Maniac wants his Heart Scale after the lesson.
do
  local r=start({157,40,{EMBER,98}},{16,1,{33},egg=true},{129,5,{150}})
  r.p.inventory[tostring(SCALE)]=1
  r.p.flags[tostring(MET)]=nil
  visit(r,maniac,{})
  check(said(r,9) and not said(r,10),"he introduces himself first")
  visit(r,maniac,{2});check(said(r,15) and r:count(SCALE)==1,"no Egg")
  visit(r,maniac,{3});check(said(r,14) and r:count(SCALE)==1,"a young Magikarp has forgotten nothing")
  visit(r,maniac,{});check(said(r,11) and r:count(SCALE)==1,"no choice")
  visit(r,maniac,{1},{{"x","z"}})
  check(said(r,11) and r:count(SCALE)==1 and #r.p.party[1].moves==2,"giving up costs nothing")
  visit(r,maniac,{1},{{"z","z","z"}})
  check(said(r,25) and r:count(SCALE)==0 and #r.p.party[1].moves==3,"a move for a Heart Scale")
  visit(r,maniac,{1});check(said(r,11) and #r.opened==0,"and not without one")
  saved(r,"the party")
end

-- 8. Draco Meteor: Dragon, friendship 255, and not known yet.
do
  local r=start({157,40,{EMBER,98},255})
  visit(r,wilma,{});check(said(r,26) and said(r,29),"nothing for a party without a Dragon")
  r=start({157,40,{EMBER,98},255},{147,30,{35},254},{16,1,{33},egg=true},{149,60,{DRACO},255})
  visit(r,wilma,{1});check(said(r,32),"a Typhlosion is no Dragon")
  visit(r,wilma,{2});check(said(r,31),"254 is not enough")
  visit(r,wilma,{3});check(said(r,33),"no Egg")
  visit(r,wilma,{4});check(said(r,34),"Dragonite knows it")
  eq(#r.opened,0,"no screen for any of them")
  r.p.party[2].friendship=255
  visit(r,wilma,{2},{{"x","z"}});check(said(r,62) and said(r,28) and #r.p.party[2].moves==1,"given up")
  visit(r,wilma,{2},{{"z","z","z"}})
  check(said(r,42) and r.p.party[2].moves[2]==DRACO,"Dratini learns Draco Meteor")
  eq(r.p.party[2].pp["434"],5,"with 5 PP")
  check(r.opened[1].tutor and #r.opened[1].list==1,"the tutor offers only that")
  visit(r,wilma,{});check(said(r,29),"now every Dragon knows it")
end

-- 9. The ultimate moves, for the last form of a starter.
do
  local r=start({157,40,{EMBER,98},255},{160,40,{55},255},{154,40,{75},255},{155,40,{33},255},{6,40,{EMBER},100})
  for i,id in ipairs({307,308,338}) do
    visit(r,elder,{i},{{"z","z","z"}})
    local moves=r.p.party[i].moves
    eq(moves[#moves],id,"ultimate move "..id)
  end
  visit(r,elder,{1});check(#r.opened==0,"once each")
  visit(r,elder,{4});check(#r.opened==0 and #r.p.party[4].moves==1,"not for a Cyndaquil")
  visit(r,elder,{5});check(#r.opened==0,"nor without friendship")
end

-- 10. The effort ribbon next door, for the first who can fight.
do
  local r=start({157,40,{EMBER,98},255,evs={252,252,5,0,0,0}})
  local function ask() r.messages={};r:go(EAST,8,6,"up") end
  local function told(id) return r.messages["634/"..id]~=nil end
  ask();check(told(5) and told(13),"509 is not enough")
  r.p.party[1].evs={252,252,2,0,0,0}
  ask();check(told(10),"506 is a little less")
  r.p.party[1].evs={252,252,6,0,0,0}
  ask();check(told(6) and told(7) and told(8),"510 earns it")
  ask();check(told(14) and not told(5),"and it is seen the next time")
  saved(r,"the ribbon")
end
T.finish()
