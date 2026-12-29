-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/ops_common_test.lua
-- Every command of ops/Common.lua, ops/Money.lua and ops/Seals.lua once, then
-- the places that use them with their real scripts.
local T=require("tests.harness").suite("HeartGold common commands")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
-- Regions that may not be open yet hold most of the scripts.
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  local region=Maps.region[id]
  if region=="olivine" or region=="cianwood" or region=="cliffs" then Maps[id]=row end
end
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Index=require("src.core.game4.field.ops.Index")
local Script=require("src.core.game4.field.Script")
local Boxes=require("src.core.game4.field.Boxes")
local Records=require("src.core.game4.Records")
local Profile=require("src.core.game4.Profile")
local Identity=require("src.core.game4.Identity")
local Roster=require("src.core.game4.battle.Roster")
local SaveCheck=require("src.core.game4.SaveCheck")
local Dialogue=require("src.core.game4.Dialogue")
local check,eq=T.check,T.eq
local text=Dialogue.new(cart)

local function start(sprite) return Run.new(cart,goldenrod(sprite or 0,155)) end
local r=start()
local ran={}
-- Runs one command as the running script would, to its end. waits answers what
-- it stops for: a number of seconds, tracks, a task or a list.
local function run(op,...)
  local s,args=r.s,{...}
  ran[op]=true
  local entry=assert(Index.ops[op],"no command "..op)
  local thread=coroutine.create(function() entry.run(s,unpack(args)) end)
  r.ev.thread=thread
  local ok,kind,a=coroutine.resume(thread)
  local steps={}
  while true do
    if not ok then error(debug.traceback(thread,kind)) end
    if coroutine.status(thread)=="dead" then break end
    steps[#steps+1]={kind,a}
    local answer
    if kind=="move" then
      local Movement=require("src.core.game4.field.Movement")
      local ticks=0
      while not Movement.update(a,1/30) do
        ticks=ticks+1
        if r.each then r.each(ticks) end
        assert(ticks<1000)
      end
      steps[#steps].ticks=ticks+1
    elseif kind=="task" then
      local ticks=0
      repeat
        ticks=ticks+1
        local done=a:update(1/30)
        if r.each then r.each(ticks) end
        if r.game.namingScreen then r.typing(r.game.namingScreen) end
        assert(ticks<1000)
      until done
      steps[#steps].ticks=ticks
    elseif kind=="list" then answer=r.pick or 0xfffe end
    ok,kind,a=coroutine.resume(thread,answer)
  end
  r.ev.thread=nil
  return steps
end
local V=0x8004
-- A number from 0x4000 on would be a variable, so scripts put it in one.
local function big(n) r.s:set(0x8007,n%65536);return 0x8007 end
local function answer(op,...) run(op,...);return r.s:get(V) end
local function fresh(object)
  r=start()
  r.s=Script.new(r.game,object)
  r.s.bank=40
end
local function party(...)
  r.p.party={...}
  for _,mon in ipairs(r.p.party) do Identity.prepare(cart,mon) end
  Roster.prepare(cart,r.p)
end
local function saves(what)
  r.p.actors=r.w:snapshot(r.p.map)
  local good,why=SaveCheck.check(cart,r.p,r.w)
  r.p.actors=nil
  check(good,what.." can be saved: "..tostring(why))
  check(r:continue(),"Continue keeps "..what)
  r.s=Script.new(r.game)
  r.s.bank=40
end

-- Flags, numbers and names.
fresh()
r.p.flags["300"],r.p.flags["301"]=true,false
r.s:set(0x8000,300)
eq(answer(35,0x8000,V),1,"a flag by variable")
r.s:set(0x8000,301)
eq(answer(35,0x8000,V),0,"a flag that is off")
run(197,2,15)
eq(r.s.buffers[3],text:message(750,15),"a move by its own number")
local low,high=99,0
for _=1,400 do local n=answer(380,V,6);low,high=math.min(low,n),math.max(high,n) end
check(low==0 and high==5,"a random number below the limit")
local hits=0
for _=1,4000 do hits=hits+answer(553,30,V) end
check(hits>1070 and hits<1390,"31 of 101 is what 30 percent means here: "..hits)
local always=0
for _=1,300 do always=always+answer(553,200,V) end
eq(always,300,"more than 100 percent is always")
eq(answer(840,185,V),1,"a Pokémon Center")
eq(answer(840,300,V),2,"in front of the League")
eq(answer(840,76,V),0,"a town")
run(839,1);run(573)

-- Menus of the older kind.
for _,kind in ipairs({{64,191},{65,204}}) do
  r.s.bank=kind[2]
  run(kind[1],1,1,0,1,V)
  run(66,61,7)
  run(66,63,9)
  eq(#r.s.options,2,"two choices")
  eq(r.s.options[1].text,text:message(kind[2],61,r.s.buffers),"the words come from bank "..kind[2])
  r.pick=9
  local steps=run(67)
  check(steps[1][1]=="list" and r.s:get(V)==9,"the choice is stored")
  r.pick=nil
  run(67)
  eq(r.s:get(V),0xfffe,"B leaves the menu")
end

-- The party.
fresh()
local before=#r.p.party
r.p.box={}
eq(answer(137,72,15,0,0,0,V),1,"a Pokémon joins")
local tentacool=r.p.party[before+1]
check(tentacool.species==72 and tentacool.level==15 and tentacool.ball==4 and tentacool.pid and #tentacool.ivs==6
  and tentacool.metLevel==15 and tentacool.metLocation==Maps[185].section and not tentacool.item,"with all it needs")
check(tentacool.hp==tentacool.maxHp and tentacool.hp>0 and #tentacool.moves>0,"and ready to fight")
check(r.p.seen["72"] and r.p.caught["72"],"and in the Pokédex")
saves("a gift")
while #r.p.party<6 do answer(137,72,15,0,0,0,V) end
eq(answer(137,238,5,150,0,12,V),0,"no room in the party")
check(#r.p.party==6 and #r.p.box==0 and not r.p.caught["238"],"and nothing given or noted")
for i=1,540 do r.p.box[i]={species=19,level=2} end
eq(answer(137,238,5,150,0,12,V),0,"nor with full Boxes")
check(#r.p.party==6 and #r.p.box==540,"the Boxes stay as they are")
eq(answer(507,V),0,"no room in the Boxes")
r.p.box={}
eq(answer(507,V),540,"empty Boxes")
r.p.party[6]=nil
eq(answer(137,238,5,150,0,12,V),1,"room again")
check(r.p.party[6].item==150 and r.p.party[6].ability==12,"with its item and ability")
party({species=155,level=12,isStarter=true},{species=29,level=5},{species=32,level=9},{species=81,level=30},
  {species=175,level=1,egg=true,eggCycles=10})
eq(answer(239,1,V),1,"a female")
eq(answer(239,2,V),0,"a male")
eq(answer(239,3,V),2,"neither")
eq(answer(389,V,29),1,"a species that is there")
eq(answer(389,V,175),0,"an Egg doesn't count")
eq(answer(517,175,V),1,"here it does")
eq(answer(517,150,V),0,"one that isn't there")
eq(answer(434,V,9),2,"two up to level 9, without the Egg")
eq(answer(733,10,V),1,"the first one is a Fire type")
eq(answer(733,11,V),0,"and not a Water type")
local hp=r.p.party[1].hp
r.p.party[1].hp=0
eq(answer(733,3,V),1,"then the next one that can fight")
r.p.party[1].hp=hp
r.p.party[1].mood=100
run(732,20);run(732,20)
eq(r.p.party[1].mood,127,"no mood above 127")
run(732,226)
eq(r.p.party[1].mood,97,"a bad mood is signed")
eq(answer(480,V,1,12),0,"no Ribbon")
run(481,1,12)
eq(answer(480,V,1,12),1,"a Ribbon")
eq(answer(480,V,2,12),0,"only for that one")
eq(answer(825,0,V),0,"no leaves")
r.p.party[1].shinyLeaves=15
run(826,0)
eq(answer(825,0,V),4,"four leaves make no crown")
r.p.party[1].shinyLeaves=31
eq(answer(825,0,V),5,"five leaves")
run(826,0)
eq(answer(825,0,V),6,"a crown")
saves("Ribbons and leaves")

-- The Pokédex and the records.
fresh()
eq(answer(477,2,V),0,"no National Pokédex")
run(477,1,V)
eq(answer(477,2,V),1,"the National Pokédex")
r.p.caught={}
local numbers=cart:member("a/1/3/8",0)
local johto=0
for id=1,493 do
  if numbers:byte(2*id+1)+numbers:byte(2*id+2)>0 then
    johto=johto+1
    if id~=151 and id~=251 then r.p.caught[tostring(id)]=true end
  end
end
eq(johto,256,"the size of the Johto Pokédex")
eq(answer(423,V),1,"all of Johto without Mew and Celebi")
r.p.caught["1"]=nil
eq(answer(423,V),r.p.caught["1"]==nil and numbers:byte(3)+numbers:byte(4)>0 and 0 or 1,"one missing")
eq(answer(424,V),0,"not all of the world")
for id=1,493 do r.p.caught[tostring(id)]=true end
for _,id in ipairs({151,251,385,386,489,490,491,492,493}) do r.p.caught[tostring(id)]=nil end
eq(answer(424,V),1,"all that can be caught")
r.p.caught["150"],r.p.caught["151"]=nil,true
eq(answer(424,V),0,"Mew doesn't stand in for Mewtwo")
r=start();r.s=Script.new(r.game)
run(420,50);run(420,50)
eq(Records.get(r.p,50),2,"a count goes up")
Records.add(r.p,50,10^8)
eq(Records.get(r.p,50),999999,"to its limit")
Records.add(r.p,72,10^6);Records.add(r.p,148,10^6);Records.add(r.p,0,10^12)
check(Records.get(r.p,72)==65535 and Records.get(r.p,148)==9999 and Records.get(r.p,0)==999999999,"each kind has its own")
run(515,0);run(515,26)
eq(Records.get(r.p,2),10001,"what an event is worth")
for _=1,10001 do Records.score(r.p,26) end
eq(Records.get(r.p,2),99999999,"the highest score")
saves("records")

-- Money and coins.
fresh()
r.p.money=999000
run(110,500)
eq(r.p.money,999500,"money")
run(110,5000)
eq(r.p.money,999999,"never more than a million less one")
run(115)
eq(answer(119,V),0,"no coins")
run(120,big(49990))
eq(answer(119,V),49990,"coins")
eq(answer(533,V,10),1,"ten more fit")
eq(answer(533,V,11),0,"eleven don't")
eq(answer(532,V,49990),1,"enough coins")
eq(answer(532,V,49991),0,"not enough")
run(120,500)
eq(answer(119,V),50000,"the case is full")
run(121,big(60000))
eq(answer(119,V),50000,"nothing is taken from someone who has less")
run(121,big(49000))
r.s:set(0x8000,1001)
eq(answer(570,V,0x8000),0,"not enough for a price in a variable")
run(569,0x8000)
eq(answer(119,V),1000,"so nothing goes")
r.s:set(0x8000,400)
eq(answer(570,V,0x8000),1,"enough for this one")
run(569,0x8000)
eq(answer(119,V),600,"and it is paid")
saves("coins")
local holder=coroutine.create(function() end)
r.ev.thread=holder
for _,box in ipairs({{116,0,20,2},{118,1}}) do ran[box[1]]=true;Index.ops[box[1]].run(r.s,unpack(box,2)) end
local points=Boxes.get(r.game,"points")
check(points.kind==1 and points.x==20 and points.y==2,"the box shows Battle Points now")
Index.ops[117].run(r.s);ran[117]=true
eq(Boxes.get(r.game,"points"),nil,"and goes away")
local id,count=Boxes.count(r.p,0)
eq(count,600,"coins in the box")
eq(text:message(191,id,{("%5d"):format(count)}),"600 Coins","and its words")
Index.ops[452].run(r.s,72,1);ran[452]=true
local picture=Boxes.get(r.game,"picture")
check(picture.species==72 and picture.female and r.p.seen["72"],"a picture, which counts as seen")
Index.ops[453].run(r.s);ran[453]=true
eq(Boxes.get(r.game,"picture"),nil,"put away")
Index.ops[593].run(r.s);ran[593]=true
r.p.playtime,r.p.badges=3600*12+60*7,3
r.p.caught={["1"]=true}
local place,lines=Boxes.stats(r.p,text)
check(Boxes.get(r.game,"stats") and place==text:message(279,Maps[185].section) and #lines==4,"what would be saved")
check(lines[1][2]==r.p.name and lines[2][2]=="3" and lines[3][2]:find("1$") and lines[4][2]:find("12:07$"),
  "name, Badges, Pokédex and time: "..lines[1][2]..","..lines[2][2]..","..lines[3][2]..","..lines[4][2])
Index.ops[594].run(r.s);ran[594]=true
eq(Boxes.get(r.game,"stats"),nil,"gone")
Index.ops[593].run(r.s)
r.ev.thread=coroutine.create(function() end)
eq(Boxes.get(r.game,"stats"),nil,"a window ends with its script")
r.ev.thread=nil

-- Seals.
fresh()
eq(answer(133,29,V),0,"no seals")
run(134,29,3)
eq(answer(133,29,V),3,"three seals")
run(134,29,97)
eq(answer(133,29,V),3,"all or none")
run(134,29,96)
eq(answer(133,29,V),99,"99 at most")
run(134,29,big(-4))
eq(answer(133,29,V),95,"a negative number takes them")
run(134,29,big(-96))
eq(answer(133,29,V),95,"unless there are too few")
run(134,29,big(-95))
eq(r.p.seals.owned["29"],nil,"none left")
run(134,30,97)
r.p.seals.capsules["1"]={{id=30,x=1,y=1},{id=30,x=2,y=1}}
eq(answer(133,30,V),99,"those on a capsule count")
run(134,30,1)
eq(r.p.seals.owned["30"],97,"so no more of them fit")
run(135,0x8000,0x8001,0x8002)
local total=0
for _,n in pairs(r.p.seals.owned) do total=total+n end
eq(total,100,"three seals drawn")
for i=0,2 do local id=r.s:get(0x8000+i);check(id>=1 and id<=77 and id~=30,"one that there is room for") end
for id=1,77 do r.p.seals.owned[tostring(id)]=id~=30 and 99 or 97 end
r.p.seals.owned["5"]=97
run(135,0x8000,0x8001,0x8002)
check(r.s:get(0x8000)==5 and r.s:get(0x8001)==5 and r.s:get(0x8002)==0 and r.p.seals.owned["5"]==99,"only two fitted")
saves("seals")
eq(answer(572,V),77,"the kinds of seals, which the PC asks for")
-- Both open a screen. ball_capsules_test.lua plays them.
run(156)
check(r.game.pc and r.game.pc.number==1,"the capsule editor")
r.game.pc=nil
run(278,0)
check(r.game.menu and #r.game.menu.items==7 and r.game.fieldPanel,"the seal shop")
r.game.menu,r.game.fieldPanel=nil,nil
run(580,0,34);run(850,1,34)
check(r.s.buffers[1]=="Party Seal B" and r.s.buffers[2]=="Party Seal Bs","their names")

-- People and warps.
fresh()
local someone=r.w:allObjects(185)[1]
run(341,someone.id,2);eq(someone.dir,"left","somebody faces left")
run(344,someone.id,3);eq(someone.dir,"right","and right")
eq(answer(622,someone.id,V),3,"which can be asked")
eq(answer(622,99,V),0,"nobody looks up")
run(338,someone.id,5,6)
check(someone.x==5 and someone.z==6,"moved")
run(342,0,3,4)
local warp=r.w.events[185].warps[1]
check(warp.x==3 and warp.z==4,"a warp moved")
r:go(76,352,370)
r:go(185,8,13)
local o,w=r.w:object(185,someone.id),nil
r.w:allObjects(185);w=r.w.events[185].warps[1]
check((o.x~=5 or o.z~=6) and (w.x~=3 or w.z~=4),"and both are back after leaving")
fresh()
eq(answer(445,V),0,"no earlier map")
r.p.previousMap=76
eq(answer(445,V),76,"the map before the last door")
local pair={}
for _,at in ipairs(r.w:allObjects(185)) do pair[#pair+1]=at end
pair[1].trainer,pair[2].trainer,pair[1].script,pair[2].script=40,40,3039,5039
pair[1].dir="left"
r.s.object=pair[1]
run(454)
check(pair[1].movement==16 and pair[2].movement==16 and pair[2].dir=="left" and pair[3].movement~=16,
  "a trainer and the partner keep looking left")
r.s.object=nil
run(454)

-- The partner.
fresh()
r.game.follower=nil
eq(answer(730,V),1,"no partner")
local function beside(dx,dz,dir)
  r.game.follower={x=r.p.x+dx,z=r.p.z+dz,dir=dir or "up"}
  return r.game.follower
end
beside(0,0)
eq(answer(730,V),1,"one that is still inside the player")
r.p.x,r.p.z,r.p.dir=8,13,"up"
local f=beside(0,1)
eq(answer(730,V),0,"one that is out")
local shown=true
r.each=function() shown=shown and r.game:followerVisible() end
local steps=run(598,1)
eq(steps[1].ticks,9,"a step and a turn")
check(shown,"it never disappears")
check(r.p.x==8 and r.p.z==14 and r.p.dir=="up" and f.x==8 and f.z==13 and f.dir=="up","they changed places")
check(not f.talking and f.turned,"and the partner keeps looking there")
run(598,2)
check(r.p.z==13 and f.z==14 and f.dir=="up" and r.p.dir=="up","and back, the other way round")
steps=run(734,2)
check(steps[1].ticks>=2*8 and f.x==8 and f.z==14 and not f.jump,"two jumps on the spot: "..steps[1].ticks)
local largest=0
r.each=function() largest=math.max(largest,f.scale or 1) end
steps=run(731)
check(steps[1].ticks==30 and math.abs(largest-1.5)<1e-9 and not f.scale,"it grows for a second")
r.each=nil
r.p.party[1].species=50
eq(#run(734,1),0,"Diglett can't jump")

-- The PC.
r:go(185,11,13)
r.s=Script.new(r.game)
run(500,90)
local pc=r.game.scriptDoor
check(pc and pc.tag==90 and (pc.id==33 or pc.id==138) and pc.open.frames>1 and pc.close.frames>1,"the PC's animations")
run(501,91)
check(not pc.clip,"another number isn't this one")
run(501,90)
check(pc.clip==pc.open,"it turns on")
do
  local cell=r.w:cell(185,11,12)
  local set=require("src.core.game4.Nitro").textures(cart:member("a/0/7/0",cart:member("a/0/4/2",cell.area):byte(1)))
  pc:seek(5)
  local lit
  for _,pose in ipairs(pc:sample(set)) do lit=lit or pose.shows end
  eq(lit,"pc_moni.4","a room's PC, with its screen")
end
run(502,90)
check(pc.clip==pc.close,"and off")

-- Primo. These passwords come from the same steps the other way round.
fresh()
local Primo=require("src.core.game4.field.Primo")
local words=cart:member("a/2/1/2",0)
local count=#words/4
local function word(i) return words:byte(4*i+1)+words:byte(4*i+2)*256 end
local bit=require("bit")
local function left(b,n,by)
  for _=1,by do
    local carry=math.floor(b[1]/128)
    for i=1,n-1 do b[i]=b[i]%128*2+math.floor(b[i+1]/128) end
    b[n]=b[n]%128*2+carry
  end
end
local function password(id,gift)
  local b={6*16+gift,math.floor(id/256),id%256}
  b[4]=(b[1]+b[2])*b[3]%256
  b[2],b[3]=bit.bxor(b[2],b[1]),bit.bxor(b[3],b[1])
  left(b,3,b[4]%16)
  local mask=bit.bor(math.floor(b[4]/16),bit.band(b[4],0xf0))
  for i=1,3 do b[i]=bit.bxor(b[i],mask) end
  left(b,4,5)
  local at,out=0,{}
  for i=1,4 do at=(at+b[i])%count;out[i]=word(at) end
  return out
end
r.p.trainerId=31337
for gift=0,10 do
  local p=password(31337,gift)
  eq(Primo.read(cart,31337,p),gift,"password "..gift)
  eq(Primo.read(cart,31338,p),nil,"not for somebody else")
  if gift<8 then
    eq(answer(498,V,unpack(p)),gift+1,"a wallpaper")
    eq(answer(498,V,unpack(p)),0,"only once")
    eq(answer(499,V,unpack(p)),255,"and nothing else")
  else
    eq(answer(498,V,unpack(p)),255,"no wallpaper")
    eq(answer(499,V,unpack(p)),gift,"another reward")
  end
end
eq(answer(498,V,1,2,3,4),255,"any four words")
saves("wallpapers")

-- Friend groups.
fresh()
eq(answer(465,0,0,V),0,"no group")
r.typing=function(screen) screen:action("return") end
run(465,4,V)
eq(r.s:get(V),1,"no name was given")
r.typing=function(screen) screen.name={"R","e","d"};screen:action("return") end
run(465,4,V)
eq(r.s:get(V),0,"a name")
eq(answer(465,0,0,V),0,"a group needs a leader as well")
run(465,6)
eq(answer(465,0,0,V),1,"the player leads it")
eq(answer(465,1,0,V),1,"and has joined it")
run(465,2,1,2);run(465,3,1,3)
check(r.s.buffers[3]=="Red" and r.s.buffers[4]==r.p.name,"its name and leader")
run(465,4,V)
eq(r.s:get(V),2,"that name is taken")
r.p.groups["2"]={name="Blue",leader="B",gender=1,id=5}
eq(answer(465,1,2,V),0,"another group")
run(465,5,2)
eq(answer(465,1,2,V),1,"joined")
eq(answer(465,7,V),0,"not four others")
for i=3,5 do r.p.groups[tostring(i)]={name="G"..i,leader="B",gender=1,id=i} end
eq(answer(465,7,V),1,"four others")
saves("groups")

-- The original's menu is away between these two, see Choices.lua.
run(746)
check(r.game.menuAway,"a script takes the lower screen")
run(747)
check(not r.game.menuAway,"and gives it back")

for _,name in ipairs({"Common","Money","Seals"}) do
  for op in pairs(require("src.core.game4.field.ops."..name).ops) do check(ran[op],"command "..op.." was run") end
end

-- Real scripts. The man in the Pokémon School founds a group.
local function heard(run,bank) local n=0;for key in pairs(run.messages) do if key:find("^"..bank.."/") then n=n+1 end end;return n end
r=start()
r:go(159,13,9)
r.choose=function(_,list) return 1 end
do
  local Naming=require("src.core.game4.field.Naming")
  local new=Naming.new
  function Naming.new(...)
    local screen=new(...)
    local update=r.ev.update
    r.ev.update=function(...)
      r.ev.update=update
      if r.game.namingScreen then screen.name={"A"};screen:action("return") end
      return update(...)
    end
    return screen
  end
  r:talk("up")
  Naming.new=new
end
check(heard(r,204)>0,"he has something to say")
check(r.p.groups and r.p.groups["1"] and r.p.groups["1"].leader==r.p.name,"and the group exists")
check(r:continue(),"it is saved")

-- The friend in New Bark Town looks at the leaves of the one that can fight.
r=start()
r:go(384,7,8);r:talk("up")
check(r.messages["549/5"],"no leaf to talk about")
r.p.party[1].shinyLeaves=3
r:talk("up")
check(r.messages["549/7"] and r:continue(),"a first leaf")
r:talk("up")
check((r.messages["549/9"] or ""):find("2!",1,true),"two of them: "..tostring(r.messages["549/9"]))
r.p.party[1].shinyLeaves=31
r.menu=function(_,m)
  for _=1,200 do m:update(1/30) end
  m:keypressed("z")
  for _=1,20 do m:update(1/30) end
end
r:talk("up")
check(r.messages["549/11"] and r.messages["549/13"] and r.p.party[1].shinyLeaves==63,"five become a crown")
r:talk("up")
check(r.messages["549/15"] and r:continue(),"which the friend recognizes")

-- The Moomoo Farm's wife, the Seal House and the Tentacool.
r=start()
r.p.flags[tostring(0x100)],r.p.flags[tostring(0xAA)]=true,true
r:go(215,8,6);r:talk("up")
local owned=r.p.seals and r.p.seals.owned or {}
check(owned["29"]==3 and owned["34"]==3 and owned["39"]==3 and r:flag(0x101),"nine seals from Moomoo Farm")
check((r.messages["398/20"] or ""):find("Party Seal Bs") or (r.messages["398/20"] or ""):find("Flora Seal Cs"),
  "with their names: "..tostring(r.messages["398/20"]))
r=start()
r:go(229,2,7);r:talk("up")
check(r.messages["609/5"] and not r.p.seals,"no seals without the case")
r.p.inventory["434"]=1
r:talk("up")
owned,total=r.p.seals and r.p.seals.owned or {},0
for _,n in pairs(owned) do total=total+n end
check(total==3 and r:flag(0xAB9),"three seals from the Seal House")
r:talk("up")
check(r.messages["609/4"],"and no more that day")
r=start()
r.p.party={r.p.party[1]};r.p.box={}
r:go(236,10,18);r:talk("right")
check(#r.p.party==2 and r.p.party[2].species==72 and r.p.party[2].level==15,"the Tentacool in Cianwood")
check(r:continue(),"and it is saved")
r=start()
r:go(236,10,18)
local size=#r.p.party
r:talk("right")
check(size>1 and #r.p.party==size and r.messages["575/1"],"not for somebody with a partner left")

-- The way into the Embedded Tower is chosen by the cartridge's version.
r=start()
r:go(151,130,386)
r.w:allObjects(151)
local gates=r.w.events[151].warps
check(gates[5].z==385 and gates[6].z==389 and gates[7].z==385,"Route 47 puts the way to Groudon and Kyogre in place")
r:go(185,8,13)
r.w:resetObjects(151);r.w:allObjects(151)
eq(r.w.events[151].warps[5].z,389,"and leaves the cartridge's list alone")

-- The partner cuts a tree itself: it changes places with the player first.
for _,own in ipairs({true,false}) do
  r=start()
  local move=own and 1 or 2
  r.p.party={r.p.party[1],{species=16,level=10}}
  Roster.prepare(cart,r.p)
  for _,mon in ipairs(r.p.party) do Identity.prepare(cart,mon) end
  r.p.party[move].moves[1]=15
  r:go(33,629,402)
  r.p.dir="up"
  local f={x=629,z=403,y=r.p.y,dir="up"}
  r.game.follower=f
  r.game:talk()
  check(r.ev.thread and r.ev.id==10000,"a tree in the way")
  r.dt=1/30
  r:drain()
  check(not r:shown(4),"it is cut")
  if own then
    check(r.p.z==403 and f.z==402 and r.p.dir=="up" and f.dir=="up","by the partner, now in front")
    eq(r.p.party[1].mood,20,"who is happy about it")
    r:press("up")
    check(r.p.z==402 and r.game.follower.z==403,"and lets the player past")
    check(r:continue(),"with everything saved")
  else
    check(r.p.z==402 and f.z==403,"by another one, and nobody moves")
  end
end

-- The PC turns on and off with its menu.
r=start()
r:go(185,11,13)
local turned={}
local play=require("src.core.game4.field.Door").play
require("src.core.game4.field.Door").play=function(door,game,on) turned[#turned+1]=on;return play(door,game,on) end
r:talk("up")
require("src.core.game4.field.Door").play=play
check(turned[1]==true and turned[#turned]==false,"the PC in the Center: "..#turned)
eq(r.game.scriptDoor,nil,"nothing is left of it")

T.finish()
