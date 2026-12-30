-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/alph_unown_test.lua
-- What the Ruins of Alph need from other files: no Unown before a panel is
-- solved, the letter from the encounter to the party, its pictures, the Bag, and
-- the holes that keep the direction of the player.
local T=require("tests.harness").suite("HeartGold Unown")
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
local Unown=require("src.core.game4.Unown")
local Wild=require("src.core.game4.battle.Wild")
local Roster=require("src.core.game4.battle.Roster")
local Portrait=require("src.core.game4.battle.Portrait")
local SweetScent=require("src.core.game4.field.SweetScent")
local Bag=require("src.core.game4.Bag")
local check,eq=T.check,T.eq
math.randomseed(1)

local function start(map,x,z)
  local p=goldenrod(0,155)
  p.map,p.x,p.z,p.dir=map,x,z,"up"
  return Run.new(cart,p),p
end

-- Nothing in the hall before a panel, by steps or by Sweet Scent.
local r,p=start(315,14,26)
local game=r.game
local met={}
local real=game.startBattle
function game.startBattle(_,species) met[#met+1]=species end
r.random=function(a,b) return b and a or 1 end
r:load(p)
local function pace(n) for _=1,n do r:press("left");r:press("right") end end
pace(12)
eq(#met,0,"no Unown before a panel is solved")
eq(SweetScent.encounter(game),nil,"Sweet Scent brings none either")
Unown.solve(p,2)
pace(12)
check(#met>0,"they come once one is solved")
for _,species in ipairs(met) do eq(species,201,"only Unown") end
eq((SweetScent.encounter(game)),201,"and Sweet Scent works")

-- The battle knows the letter, the Pokédex notes it, and it is kept.
game.startBattle,game.world.random=real,math.random
game.audio.id=1074
local letters={}
for _=1,60 do
  game:startBattle(201,5,function() end)
  local form=game.battle.foe.form
  check(form>=10 and form<=16,"a letter from K to Q")
  letters[form]=true
  game.battle=nil
end
local n=0
for _ in pairs(letters) do n=n+1 end
eq(n,7,"each of the seven turns up")
eq(#p.seenForms["201"],7,"all of them count as seen")
eq(#Unown.caught(p),0,"none as caught")
game:startBattle(19,5,function() end)
eq(game.battle.foe.form,nil,"others have no letter")
game:startBattle(201,5,function() end)
local foe=game.battle.foe
foe.form=13
local record=Roster.catch(p,foe,4)
game.battle=nil
eq(record.form,13,"the record keeps the letter")
eq(table.concat(Unown.caught(p),","),"13","and it counts as caught")
eq(Roster.mon(cart,record).form,13,"it comes back in a battle")
check(r:continue(),"Save and Continue keep it")
p=r.p
eq(p.party[#p.party].form,13,"the letter too")

-- Every letter has its own picture, and none is the plain one.
local pictures={}
for form=0,27 do
  for _,back in ipairs({false,true}) do
    local a,b=Portrait.decode(cart,Portrait.of({species=201,form=form}),back)
    check(#a==80*80*4 and #b==#a,"picture of letter "..form)
    check(not pictures[a],"letter "..form.." has its own picture")
    pictures[a]=true
    local lift=Portrait.lift(cart,Portrait.of({species=201,form=form}),back)
    check(lift>=0 and lift<=80,"height of letter "..form)
  end
end
local plain=Portrait.decode(cart,50201,false)
check(plain~=Portrait.decode(cart,50201,false,nil,nil,nil,true),"shiny ones differ")
eq(Portrait.of({species=201}),201,"no letter is A")
check(Portrait.decode(cart,Portrait.of({species=155,form=3}),false)==Portrait.decode(cart,155,false),"nothing changes for others")

-- So do those that walk behind the player.
local Actors=require("src.core.game4.Actors")
local walkers={}
for form=0,27 do
  local sprite=Actors.follower(201,form)
  check(sprite<Actors.follower(202),"sprite of letter "..form)
  -- Sprite 428 is Bulbasaur, member 297.
  local bytes=cart:member("a/0/8/1",sprite-428+297)
  check(not walkers[bytes],"letter "..form.." walks as itself")
  walkers[bytes]=true
end
eq(Actors.follower(201),Actors.follower(201,0),"no letter is A")
eq(Actors.follower(155,3),Actors.follower(155),"nothing changes for others")

-- The Bag: the Report, and the stones of the hidden rooms.
local function use(id)
  local closed
  p.inventory[tostring(id)]=1
  local bag=require("tests.gen4.support.bag"){cart=cart,player=p,messages=game.dialogue,game=game,audio=game.audio,
    onClose=function() closed=true;game.menu=nil end}
  game.menu,game.fieldPanel=bag,nil
  bag.items,bag.selection={id},1
  bag:keypressed("z");bag:keypressed("z")
  return bag,closed
end
local bag=use(Unown.report)
check(game.menu~=bag and game.menu.pages,"the Bag opens the Report")
for _=1,6 do game.menu:update(1/30) end
game.menu:keypressed("x")
for _=1,45 do if game.menu~=bag then game.menu:update(1/30) end end
eq(game.menu,bag,"and is open after it")
game.menu=nil
for _,room in ipairs({{312,78},{316,84}}) do
  r:go(room[1],6,3);p.dir="up"
  local _,closed=use(room[2])
  check(closed and not game.menu,"the Bag closes")
  r:drain()
  check(not r:shown(0),"the wall opens")
  eq(r:count(room[2]),1,"the item stays")
end
-- Anywhere else they are what they always were.
r:go(316,6,8);p.dir="up"
local Party=require("src.core.game4.Party")
local new,asked=Party.new,nil
function Party.new() asked=true;return {} end
use(84)
Party.new,game.menu=new,nil
check(asked,"a Water Stone asks for a Pokémon")

-- Behind each of them a hole leads to the writing on the floor, and from
-- there another one to the hall. The Researcher wants to hear of all four.
local landing={[312]={324,25,6},[314]={325,25,42},[316]={327,5,42},[318]={326,5,24}}
local rooms=0
for _,flag in ipairs({0x21B,0x21D,0x21F,0x221}) do p.flags[tostring(flag)]=true end
for _,from in ipairs({312,314,316,318}) do
  local to=landing[from]
  r:go(from,6,3,"down")
  r:press("up")
  eq(r.p.map,to[1],"the room behind "..from)
  for _=1,2 do
    local map=r.p.map
    for _,t in ipairs(r.ev.data.tiles) do
      if r.p.map==map and r:reaches(map,t.x,t.z) then pcall(r.walk,r,map,t.x,t.z) end
    end
    check(r.p.map~=map,"a hole in "..map)
    check(r:continue(),"what is below can be saved")
  end
  check(r:at(315,to[2],to[3]),"it ends in the hall")
  rooms=rooms+1
  eq(r:var(0x40F1),rooms,"hidden rooms seen")
end
T.finish()
