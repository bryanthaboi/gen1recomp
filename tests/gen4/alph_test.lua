-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/alph_test.lua
-- The Ruins of Alph with the real maps, scripts and messages: the four panels
-- by keys and by touch, the falls into the hall, the hidden rooms, the
-- Researchers and the UNOWN Report. The maps are opened for this test even
-- while the region files keep them shut.
local T=require("tests.harness").suite("HeartGold Ruins of Alph")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="alph" or Maps.region[id]=="sinjoh" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local AlphPuzzle=require("src.core.game4.AlphPuzzle")
local Unown=require("src.core.game4.Unown")
local Report=require("src.core.game4.UnownReport")
local Preferences=require("src.core.game4.Preferences")
local Profile=require("src.core.game4.Profile")
local check,eq=T.check,T.eq
local REPORT,SOLVED,ROOMS=0x403E,0x40EC,0x40F1
local tick=1/30

-- The panels alone.

-- The table of one panel must already be a fair one.
local function layout(s)
  local taken,moved={},0
  for i=1,16 do
    local t=s.tiles[i]
    check(t and not taken[t.x..","..t.y],"tile "..i.." has a square of its own")
    if t then taken[t.x..","..t.y]=true end
    local home=t.x==(i-1)%4+1 and t.y==math.floor((i-1)/4)+1 and t.turns==0
    if not home then moved=moved+1 end
    check(home or not t.stuck,"tile "..i.." isn't stuck in the wrong place")
  end
  return moved
end

local function find(s,x,y)
  for i,t in ipairs(s.tiles) do if t.x==x and t.y==y then return i end end
end
-- Solves a panel. place(i,x,y) carries a tile, turn(i) turns it.
local function solve(s,place,turn)
  for i=1,16 do
    if s.clear or s.fade then break end
    local t=s.tiles[i]
    while t.turns~=0 do turn(i) end
    local x,y=(i-1)%4+1,math.floor((i-1)/4)+1
    if t.x~=x or t.y~=y then
      local other=find(s,x,y)
      if other then
        for n=0,35 do
          local fx,fy=n%6,math.floor(n/6)
          local corner=(fx==0 or fx==5) and (fy==0 or fy==5)
          if not corner and not find(s,fx,fy) then place(other,fx,fy);break end
        end
      end
      place(i,x,y)
    end
  end
end

local function wait(s,ticks) for _=1,ticks do s:update(tick) end end
local function byKeys(s)
  local function go(x,y)
    -- Around the corners: first towards the middle, then along, then out.
    local function to(axis,value,less,more)
      while s.cursor[axis]~=value do s:keypressed(s.cursor[axis]>value and less or more) end
    end
    if s.cursor.x==0 or s.cursor.x==5 then to("x",s.cursor.x==0 and 1 or 4,"left","right") end
    if s.cursor.y==0 or s.cursor.y==5 then to("y",s.cursor.y==0 and 1 or 4,"up","down") end
    to("x",math.max(1,math.min(4,x)),"left","right")
    to("y",y,"up","down")
    to("x",x,"left","right")
  end
  if not s.cursor then s:keypressed("right") end
  solve(s,function(i,x,y)
    go(s.tiles[i].x,s.tiles[i].y)
    s:keypressed("z")
    eq(s.held and s.held.index,i,"A takes the tile up")
    go(x,y)
    s:keypressed("z")
    check(s.tiles[i].x==x and s.tiles[i].y==y,"A puts the tile down")
  end,function(i)
    go(s.tiles[i].x,s.tiles[i].y)
    s:keypressed("z");s:keypressed("z")
    wait(s,9)
  end)
end

local pen={}
local touch=Preferences.touch
local function byTouch(s)
  love={mouse={isDown=function() return pen.down end,getPosition=function() return pen.x,pen.y end}}
  Preferences.touch=function(x,y) return x,y end
  local function down(x,y)
    pen.down,pen.x,pen.y=true,x*2,y*2
    s:mousepressed(pen.x,pen.y,1)
  end
  solve(s,function(i,x,y)
    local t=s.tiles[i]
    down(t.x*32+48,t.y*32+16)
    wait(s,4)
    pen.x,pen.y=(x*32+48)*2,(y*32+16)*2
    wait(s,2)
    pen.down=false
    wait(s,1)
    check(t.x==x and t.y==y,"the tile lies where it was let go of")
  end,function(i)
    local t,turns=s.tiles[i],s.tiles[i].turns
    down(t.x*32+48,t.y*32+16)
    wait(s,1)
    pen.down=false
    wait(s,10)
    eq(t.turns,(turns+1)%4,"a tap turns the tile once")
  end)
  love,Preferences.touch=nil,touch
end

local function open(puzzle,dual)
  local game={cart=cart,audio={effect=function(self,id) self.last=id end,play=function() end},
    dualScreen=dual,player={flags={},vars={},settings={[0]=0,2,0,0,0,0,0}}}
  local s
  s=AlphPuzzle.new(game,puzzle,function(done) game.closed,game.menu=done,nil end)
  game.menu=s
  wait(s,6)
  return s,game
end
for puzzle=0,3 do
  local s,game=open(puzzle,true)
  check(layout(s)>0,"panel "..puzzle.." isn't complete at first")
  byKeys(s)
  check(s.clear,"panel "..puzzle.." is complete by keys")
  eq(game.audio.last,2333,"the sound of a complete panel")
  wait(s,20)
  eq(game.closed,nil,"it glows first")
  wait(s,20)
  eq(game.closed,true,"then the panel closes")
  check(Unown.solved(game.player,puzzle),"flag of panel "..puzzle)
  for other=0,3 do if other~=puzzle then check(not Unown.solved(game.player,other),"no other flag") end end
  s,game=open(puzzle,true)
  byTouch(s)
  check(s.clear,"panel "..puzzle.." is complete by touch")
  wait(s,40)
  eq(game.closed,true,"and closes")
end

-- Leaving without solving it.
do
  local s,game=open(0,false)
  check(s.hint,"one screen shows the picture first")
  s:keypressed("z")
  check(not s.hint,"any button turns to the board")
  s:keypressed("tab")
  check(s.hint,"SELECT shows the picture again")
  s:keypressed("x")
  s:keypressed("x")
  wait(s,8)
  check(s.quit and s.quit.words,"the question comes after the button's blink")
  wait(s,60)
  eq(s.quit.no,true,"NO is chosen at first")
  s:keypressed("z");wait(s,9)
  check(not s.quit and not game.closed,"NO goes on")
  s:mousepressed(230*2,180*2,1);wait(s,80)
  s:mousepressed(220*2,100*2,1);wait(s,20)
  eq(game.closed,false,"YES leaves the panel unsolved")
  check(not Unown.solved(game.player,0),"and sets no flag")
  -- A tile that lands on another one or on a corner returns.
  s=open(0,true)
  s:keypressed("up")
  local i,t
  for n,tile in ipairs(s.tiles) do if not tile.stuck then i,t=n,tile;break end end
  love={mouse={isDown=function() return pen.down end,getPosition=function() return pen.x,pen.y end}}
  Preferences.touch=function(x,y) return x,y end
  local x,y=t.x,t.y
  for _,to in ipairs({{0,0},{s.tiles[i%16+1].x,s.tiles[i%16+1].y}}) do
    pen.down,pen.x,pen.y=true,(x*32+48)*2,(y*32+16)*2
    s:mousepressed(pen.x,pen.y,1);wait(s,4)
    pen.x,pen.y=(to[1]*32+48)*2,(to[2]*32+16)*2
    wait(s,2);pen.down=false;wait(s,1)
    check(t.x==x and t.y==y,"no way onto "..to[1]..","..to[2])
    eq(s.game.audio.last,1514,"the sound of a tile that returns")
  end
  love,Preferences.touch=nil,touch
end

-- Which letters appear.
do
  local function word(set)
    local s=""
    for _,form in ipairs(Unown.letters(cart,set)) do s=s..("ABCDEFGHIJKLMNOPQRSTUVWXYZ!?"):sub(form+1,form+1) end
    return s
  end
  eq(word(0),"ABCDEFGHIJ","Kabuto")
  eq(word(1),"RSTUV","Aerodactyl")
  eq(word(2),"KLMNOPQ","Omanyte")
  eq(word(3),"WXYZ","Ho-Oh")
  eq(word(4),"!?","the entrance")
  local p={map=315,flags={},vars={}}
  for _,map in ipairs({315,490,491,492}) do p.map=map;check(not Unown.stirs(p),"nothing on "..map.." before a panel") end
  p.map=113;check(Unown.stirs(p),"the grass outside doesn't mind")
  p.map=315
  Unown.solve(p,1)
  check(Unown.stirs(p),"one panel wakes them")
  local got={}
  for seed=1,300 do got[Unown.choose(cart,p,1074,function(n) return (seed*7)%n+1 end)]=true end
  local n=0
  for form in pairs(got) do n=n+1;check(form>=17 and form<=21,"only R to V") end
  eq(n,5,"all five of them")
  Unown.solve(p,3)
  for _,form in ipairs({17,18,19,20,21,22,23,24}) do Unown.catch(p,form) end
  local rolls
  local function random(n) rolls[#rolls+1]=n;return n==100 and rolls.at or 1 end
  rolls={at=50}
  eq(Unown.choose(cart,p,1101,random),25,"the radio brings a missing one")
  rolls={at=51}
  eq(Unown.choose(cart,p,1101,random),17,"but only half the time")
  rolls={at=1}
  eq(Unown.choose(cart,p,1074,random),17,"and not without the signal")
  Unown.catch(p,25)
  rolls={at=1}
  Unown.choose(cart,p,1101,random)
  eq(#rolls,1,"nothing is missing any more")
  eq(#Unown.caught(p),9,"a letter counts once")
  p.map=491
  for i=1,2 do eq(Unown.choose(cart,p,1101,function(n) eq(n,2,"two signs");return i end),25+i,"a sign") end
end

-- The story.
local function start(map,x,z,change)
  local p=goldenrod(0,155)
  p.map,p.x,p.z,p.dir=map,x,z,"up"
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function() end})
  r.wild={}
  function r.game.startBattle(_,species,level,after) r.wild[#r.wild+1]=species;if after then after("won") end end
  r.menu=function(self,menu)
    if menu.tiles then
      menu.hint=nil
      wait(menu,6)
      if self.leave then
        menu:keypressed("x");wait(menu,80);menu:keypressed("up");menu:keypressed("z");wait(menu,20)
      else
        byKeys(menu);wait(menu,40)
      end
      check(self.game.menu~=menu,"the panel is gone")
    else
      self.words=(self.words or "")..tostring(menu.text)
      menu:keypressed("z")
    end
  end
  return r
end
local function said(r,bank,id) return r.messages[bank.."/"..id]~=nil end

do
  -- map, panel, the hole's variable and where the fall ends
  local rooms={{312,0,0x40DD,25,6},{314,1,0x40DE,25,42},{316,2,0x40DF,5,42},{318,3,0x40E0,5,24}}
  local r=start(312,6,7)
  r.leave=true
  r:talk("up")
  eq(r.p.map,312,"leaving the panel changes nothing")
  eq(r:var(SOLVED),0,"no panel solved")
  r.leave=nil
  for n,room in ipairs(rooms) do
    r:go(room[1],6,8,"down")
    r:walk(room[1],6,7,"up")
    check(Unown.solved(r.p,room[2]),"the panel of "..room[1].." is solved")
    check(r:at(315,room[4],room[5]),"the floor drops into the hall")
    eq(r:var(SOLVED),n,"panels solved")
    eq(r:var(room[3]),1,"the hole stays")
    eq(r:count(Unown.report),1,"one UNOWN Report")
    eq(r:flag(0x110),true,"given by the assistants")
    if n==1 then check(said(r,76,0) and said(r,76,1),"their messages") end
    check(r:continue(),"the hall can be saved")
    -- The hole works again.
    r:go(room[1],6,8,"up")
    r:press("up")
    check(r:at(315,room[4],room[5]),"through the hole again")
  end
  -- The way up again.
  check(r:walk(323,6,8),"stairs lead out of the hall")
  check(r:walk(113,430,285),"and outside")
end

-- The hidden rooms: map, the item or what else, the flag's effect.
do
  local r=start(312,6,3)
  r:talk("up")
  check((r.words or ""):find("%S"),"the slab speaks")
  check(r.sounds[require("src.core.game4.field.Sound").select],"the slab opens with a sound")
  check(r:shown(0),"the wall is closed")
  for _,room in ipairs({{312,78,324,0x40DD},{316,84,327,0x40DF}}) do
    r:go(room[1],6,3)
    r.p.dir="up"
    r.p.inventory[tostring(room[2])]=1
    check(Unown.chamber(r.p,room[2]),"the item fits "..room[1])
    check(not Unown.chamber(r.p,room[2]==78 and 84 or 78),"no other item does")
    r.p.dir="down";check(not Unown.chamber(r.p,room[2]),"only in front of the writing")
    r.p.dir="up"
    local bag={game=r.game,player=r.p,messages=r.game.dialogue,onClose=function() end}
    check(Unown.use(bag,room[2]),"it is used")
    r:drain()
    eq(r:count(room[2]),1,"and not used up")
    check(not r:shown(0),"the wall opens in "..room[1])
    check(r:walk(room[1],6,3),"still there")
    r:press("up")
    if r.p.map==room[1] then r:press("up") end
    eq(r.p.map,room[3],"the room behind it")
    check(r:continue(),"and it can be saved")
  end
  r:go(314,6,3)
  r.p.dir="up"
  r.ev:begin(3,nil,{[0x8000]=0});r:drain()
  check(not r:shown(0),"Flash opens the second room")
  r:go(318,6,3,"up")
  check(r:shown(0),"without Ho-Oh the last wall stays")
  r.p.party[#r.p.party+1]={species=250,level=45}
  require("src.core.game4.Identity").prepare(cart,r.p.party[#r.p.party])
  require("src.core.game4.battle.Roster").prepare(cart,r.p)
  r:talk("up")
  check(not r:shown(0),"Ho-Oh opens it")
  -- Company or a costume keep the Escape Rope in the Bag.
  r:go(312,6,3);r.p.dir="up";r.p.flags["2401"]=true
  local bag={game=r.game,player=r.p,messages=r.game.dialogue,onClose=function() error("closed") end}
  function bag:tell(bank,id) self.notice=bank.."/"..id end
  check(Unown.use(bag,78) and bag.notice=="10/118","not with company")
end

-- The Researcher. Each step of the Report has its own condition.
do
  local r=start(321,8,5)
  local function talk(level,message,what)
    for k in pairs(r.messages) do r.messages[k]=nil end
    r:go(321,8,5,"up")
    eq(r:var(REPORT),level,what)
    check(said(r,73,message),what..": message "..message)
  end
  local function set(id,value) r.p.vars[tostring(id)]=value end
  talk(0,4,"nothing found yet")
  set(SOLVED,1);talk(0,9,"a panel, but no letter")
  for form=0,3 do Unown.catch(r.p,form) end
  talk(0,5,"one panel")
  set(SOLVED,2);talk(1,6,"two panels");talk(1,15,"nothing new")
  set(SOLVED,3);talk(2,7,"three panels")
  set(SOLVED,4);talk(3,8,"four panels");talk(3,15,"nothing new")
  Unown.catch(r.p,26)
  for form=4,24 do Unown.catch(r.p,form) end
  talk(3,15,"twenty-six kinds, but not Z")
  Unown.catch(r.p,25)
  talk(4,11,"the whole alphabet")
  talk(4,15,"no hidden room yet")
  set(ROOMS,1);talk(5,12,"the first hidden room");talk(5,15,"nothing new")
  set(ROOMS,4);talk(6,13,"all four of them")
  -- From here on the holes lead to the other halls.
  for level,map in pairs({[6]=490,[7]=492,[8]=492}) do
    set(REPORT,level);set(0x40DD,1)
    r:go(312,6,8,"up");r:press("up")
    check(r:at(map,25,6),"level "..level.." falls into "..map)
    check(r:continue(),"which can be saved")
  end
  -- The way in from outside follows, and what is written at the end of it
  -- wakes the last two letters.
  set(REPORT,5);r:go(113,430,285);r:press("up")
  check(r.p.map==323 and r.p.z<20,"the usual entrance")
  set(REPORT,6);r:go(113,430,285);r:press("up")
  eq(r.p.map,323,"the other end of the entrance")
  check(r:walk(323,25,20,"up"),"to the new writing")
  eq(r.p.map,321,"the assistant takes the player along")
  check(said(r,79,4),"the writing itself")
  eq(r:var(REPORT),7,"and the Report has another page")
  check(r:continue(),"which can be saved")
  r:go(113,430,285);r:press("up")
  eq(r.p.map,491,"now the entrance has the signs")
  check(r:walk(492,18,25),"and the stairs of the last hall")
  set(REPORT,7);talk(7,15,"one sign is missing")
  Unown.catch(r.p,27);talk(8,14,"all twenty-eight");talk(8,17,"the end")
end

-- The UNOWN Report.
do
  local r=start(321,8,5)
  local game=r.game
  local function report(level,forms,dual)
    r.p.caughtForms=nil
    for _,form in ipairs(forms) do Unown.catch(r.p,form) end
    r.p.vars[tostring(REPORT)]=level
    game.dualScreen=dual
    game.menu=Report.new(game,function() game.menu=nil end)
    wait(game.menu,6)
    return game.menu
  end
  local s=report(0,{},true)
  eq(s.pages,1,"only a cover at first")
  s:keypressed("down");eq(s.turn,nil,"nothing to turn to")
  s=report(3,{11,22,7},true)
  eq(table.concat(s.forms,","),"11,22,7","letters in the order they came")
  eq(s.pages,4,"cover, letters and two notes")
  s:mousepressed(230*2,130*2,1);wait(s,13)
  eq(s:content(),"letters","down by touch")
  s:keypressed("down");wait(s,13);eq(s:content(),"notes","down by keys")
  s:mousepressed(230*2,20*2,1);wait(s,13);eq(s.page,1,"up by touch")
  local all={26}
  for form=25,0,-1 do all[#all+1]=form end
  s=report(4,all,true)
  eq(s.forms[1]..","..s.forms[26]..","..s.forms[27],"0,25,26","in order from level 4, signs last")
  eq(s.pages,1+2+3,"two spreads of letters")
  s=report(8,all,false)
  eq(s.pages,1+2+6,"all notes")
  local turns=0
  repeat local page,lower=s.page,s.lower;s:keypressed("down");wait(s,13);turns=turns+1 until s.page==page and s.lower==lower
  eq(turns,18,"one screen shows both halves of every page")
  s:mousepressed(230*2,180*2,1)
  wait(s,60)
  eq(game.menu,nil,"CANCEL closes it")
  -- From the Bag, which stays open.
  local bag={}
  game.menu,game.fieldPanel=bag,nil
  check(Unown.use({game=game,player=r.p},Unown.report),"the Bag opens it")
  s=game.menu;wait(s,6);s:keypressed("x");wait(s,60)
  check(game.menu==bag and not game.fieldPanel,"and is there afterwards")
  check(Profile.valid(r.w,r.p),"letters are valid saved data")
end

-- The caves that open with the ruins: Lapras on Fridays, and the King's Rock.
do
  local date=os.date
  local day
  os.date=function(format,...)
    local d=date(format,...)
    if format=="*t" then d.wday=day+1 end
    return d
  end
  day=1
  local r=start(154,0,0,function(p) p.map,p.x,p.z=315,18,25 end)
  local lapras=0
  for id,o in ipairs(r.w:allObjects(154)) do if o.script==1 then lapras=o.id or id-1 end end
  local at=r.w:object(154,lapras)
  local function visit(weekday)
    day=weekday
    r:go(154,at.x,at.z+1)
    return r:shown(lapras)
  end
  check(not visit(1),"no Lapras on a Monday")
  check(visit(5),"Lapras on a Friday")
  r.ev:begin(1,r.w:object(154,lapras));r:drain()
  eq(table.concat(r.wild,","),"131","it can be fought")
  check(not visit(5),"once a day")
  os.date=date
  local man
  for _,o in ipairs(r.w:allObjects(181)) do if o.script==1 then man=o end end
  r:go(181,man.x,man.z+1,"up")
  if r:count(221)==0 then r.ev:begin(1,man);r:drain() end
  eq(r:count(221),1,"a King's Rock from the man in the well")
  r.ev:begin(1,man);r:drain()
  eq(r:count(221),1,"only one")
end
T.finish()
