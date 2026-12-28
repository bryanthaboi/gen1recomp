-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/goldenrod_houses_test.lua
-- The rest of Goldenrod with its real scripts: Bill's house, the Name Rater,
-- the friendship checker, the north-east house and the Magnet Train station.
-- And two of the same trade in Kanto: Lavender's Name Rater and Daisy.
local T=require("tests.harness").suite("HeartGold Goldenrod houses")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Maps=require("src.core.game4.Maps")
local CITY,STATION,BILL,FRIENDS,CORNER,RATER=76,197,203,204,205,206
local LAVENDER,DAISY=437,504
for _,id in ipairs({STATION,BILL,FRIENDS,CORNER,RATER,LAVENDER,DAISY}) do Maps[id]=Maps.all[id] end
local Run=require("tests.gen4.support.field_run")
local SaveCheck=require("src.core.game4.SaveCheck")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq=T.check,T.eq
local HIDE_BILL,GOT_EEVEE,POWER,ASKED,PASS_VAR,BILL_BACK=574,149,280,291,0x410B,0x410D
local EEVEE,PASS=133,480

local function start(change)
  local p=goldenrod(0,155)
  if change then change(p) end
  return Run.new(cart,p)
end
local function visit(r,map,x,z,face)
  r.messages={}
  r:go(map,x,z,face)
end
-- Only these messages of a bank were shown.
local function told(r,bank,...)
  local want,list={},{...}
  for _,id in ipairs(list) do want[bank.."/"..id]=true end
  for key in pairs(r.messages) do
    if key:match("^"..bank.."/") and not want[key] then return false,key end
  end
  for key in pairs(want) do if not r.messages[key] then return false,"no "..key end end
  return true
end
local function saved(r,what)
  local ok,why=SaveCheck.check(cart,r.p,r.w)
  check(ok,what..": "..tostring(why))
  check(ok and r:continue(),what.." is kept")
end

-- 1. Every door leads in and out again.
do
  local r=start()
  for _,door in ipairs({{348,349,STATION},{341,366,BILL},{373,362,FRIENDS},{376,335,CORNER},{352,334,RATER}}) do
    local into=r.w:warp(CITY,door[1],door[2])
    eq(into and into.map,door[3],"the door at "..door[1]..", "..door[2])
    local out=r.w:warp(door[3],into.toX,into.toZ)
    check(out and out.map==CITY and out.toX==door[1] and out.toZ==door[2],"and out by the same one")
  end
end

-- 2. Bill is away until he has been met in Ecruteak City.
do
  local r=start(function(p) p.flags[tostring(HIDE_BILL)]=true end)
  r:go(BILL,4,7)
  check(not r:shown(0),"Bill is out")
  visit(r,BILL,5,6,"up")
  check(told(r,586,9),"his mother says where he is")
  visit(r,BILL,2,7,"up")
  check(told(r,586,11),"his sister has no number to give yet")
  check(not r.p.contacts["9"],"Bill is not in the Pokégear")
end

-- 3. Eevee, once, and never with a full party.
local function home(p)
  p.flags[tostring(HIDE_BILL)]=false
  p.vars[tostring(BILL_BACK)]=1
end
do
  local r=start(home)
  local before=#r.p.party
  check(before<6,"room for one more")
  r:go(BILL,4,7)
  check(r:shown(0),"Bill is back")
  visit(r,BILL,5,6,"up")
  check(told(r,586,10),"his mother is glad")

  r.refuse[1]=true
  visit(r,BILL,8,6,"up")
  check(told(r,586,0,5),"no thanks")
  eq(#r.p.party,before,"and no Eevee");check(not r:flag(GOT_EEVEE),"but he will ask again")

  r.refuse[1]=nil
  local filler={}
  while #r.p.party<6 do
    local m={species=16,level=5,moves={33},pp={}};filler[#filler+1]=m;r.p.party[#r.p.party+1]=m
  end
  visit(r,BILL,8,6,"up")
  check(told(r,586,0,4),"a full party is turned away")
  eq(#r.p.party,6,"with nothing sent to a Box");check(not r:flag(GOT_EEVEE),"Eevee waits")
  for _=1,#filler do table.remove(r.p.party) end

  r.names.pokemon="Vee"
  visit(r,BILL,8,6,"up")
  check(told(r,586,0,1,2,3,7),"Bill hands Eevee over")
  local eevee=r.p.party[before+1]
  check(eevee and eevee.species==EEVEE and eevee.level==5,"Eevee at level 5")
  eq(eevee.nickname,"Vee","with the name that was typed")
  check(r:flag(GOT_EEVEE),"the flag is set")
  saved(r,"Eevee")
  visit(r,BILL,8,6,"up")
  check(told(r,586,6),"there is only one")
  eq(#r.p.party,before+1,"and no second Eevee")
end
do -- Keeping the species' name, by either answer.
  for _,blank in ipairs({true,false}) do
    local r=start(home)
    if blank then r.game.naming=function(_,_,_,after) after(nil) end
    else r.names.pokemon=r.game.dialogue:message(237,EEVEE) end
    visit(r,BILL,8,6,"up")
    local eevee=r.p.party[#r.p.party]
    check(eevee.species==EEVEE and eevee.nickname==nil,"no nickname")
    check(told(r,586,0,1,2,3,7),"the scene goes on")
  end
end
do -- Bill's number.
  local r=start(home)
  r.refuse[3]=true
  visit(r,BILL,2,7,"up")
  check(told(r,586,12,15) and not r.p.contacts["9"],"the number can be refused")
  r.refuse[3]=nil
  visit(r,BILL,2,7,"up")
  check(told(r,586,12,13) and r.p.contacts["9"],"Bill is in the Pokégear")
  visit(r,BILL,2,7,"up")
  check(told(r,586,15),"what he is good for")
  saved(r,"Bill's number")
end

-- 4. The Name Rater.
do
  local typed,asked
  local r=start(function(p)
    p.party[2]={species=16,level=9,moves={33},pp={},nickname="Pidge",friendship=70}
    p.party[3]={species=19,level=9,moves={33},pp={},nickname="Rat",otId=(p.trainerId+1)%65536,otName="Joey"}
    p.party[4]={species=175,level=1,moves={45},pp={},egg=true,steps=100}
    -- Only the lower half of the number is shown and compared.
    p.party[5]={species=21,level=9,moves={64},pp={},otId=p.trainerId}
  end)
  r.game.naming=function(_,kind,mon,after) asked={kind,mon};after(typed) end
  local member
  r.menu=function(_,menu)
    if not member then return menu:keypressed("x") end
    menu.cursor=member
    menu:keypressed("z")
  end
  local function rate(slot,name)
    member,typed,asked=slot,name,nil
    visit(r,RATER,5,4,"up")
  end
  r.refuse[1]=true
  rate(2,"Bird")
  check(told(r,591,0,5) and not asked,"no critique")
  r.refuse[1]=nil
  rate(nil)
  check(told(r,591,0,1,5) and not asked,"nobody picked")
  rate(2,"Bird")
  check(told(r,591,0,1,2,3,4),"a better name")
  check(asked and asked[1]=="pokemon" and asked[2]==r.p.party[2],"the name screen shows the one picked")
  eq(r.p.party[2].nickname,"Bird","is written down")
  rate(2,"Bird")
  check(told(r,591,0,1,2,3,6),"the same name again")
  eq(r.p.party[2].nickname,"Bird","stays")
  rate(2,nil)
  check(told(r,591,0,1,2,3,6),"nothing typed")
  eq(r.p.party[2].nickname,"Bird","changes nothing")
  local species=r.game.dialogue:message(237,16)
  rate(2,species)
  check(told(r,591,0,1,2,3,4),"the species' own name is a change")
  eq(r.p.party[2].nickname,nil,"and takes the nickname away")
  rate(2,species)
  check(told(r,591,0,1,2,3,6),"but only once")
  rate(3,"Mine")
  check(told(r,591,0,1,7) and not asked,"another Trainer's name is impeccable")
  eq(r.p.party[3].nickname,"Rat","and can't be changed")
  rate(4,"Omelette")
  check(told(r,591,0,1,8) and not asked,"an Egg is merely an Egg")
  eq(r.p.party[4].nickname,nil,"without a name")
  rate(5,"Beaky")
  check(told(r,591,0,1,2,3,4),"one caught here and marked as the player's own")
  -- The question about a new name can be refused on its own.
  local advance=r.game.advance
  r.game.advance=function(g,key)
    return advance(g,g.prompt and r.messages["591/2"] and "x" or key)
  end
  rate(2,"Bird")
  check(told(r,591,0,1,2,5) and not asked,"a second thought")
end

-- 5. How much the first who can fight likes the player.
do
  local r=start()
  r.p.party={r.p.party[1],{species=16,level=9,moves={33},pp={},friendship=255}}
  for _,case in ipairs({{255,1},{250,1},{249,2},{200,2},{199,3},{150,3},{149,4},{100,4},{99,5},{50,5},{49,6},{0,6}}) do
    r.p.party[1].friendship=case[1]
    visit(r,FRIENDS,5,6,"up")
    check(told(r,585,0,case[2]),"friendship "..case[1].." earns message "..case[2])
  end
  visit(r,FRIENDS,2,7,"up");check(told(r,585,8) or told(r,585,7),"the man at home talks")
  visit(r,FRIENDS,8,6,"up");check(told(r,585,7) or told(r,585,8),"and so does the woman")
end

-- 6. The north-east house.
do
  local r=start()
  visit(r,CORNER,8,7,"up");check(told(r,590,0),"PP")
  visit(r,CORNER,2,6,"up");check(told(r,590,1),"and where to get it back")
end

-- 7. The station: no way in without power.
do
  local r=start()
  r:go(STATION,6,17)
  check(r:shown(0),"the attendant is at the gate")
  visit(r,STATION,6,9,"up")
  check(told(r,587,0),"no train yet")
  r.p.dir="up"
  check(not r:press("up") and r:at(STATION,6,9),"he stands in the way")
  check(not r:reaches(STATION,6,7) and not r:reaches(STATION,4,3),"and there is no other")
  visit(r,STATION,14,9,"up")
  check(told(r,587,9),"the sign")
  saved(r,"the station")
  r:go(STATION,6,16)
  r:walk(CITY,348,351)
  eq(r.p.map,CITY,"back in town")

  -- Once Kanto's Power Plant runs again.
  local on=start(function(p) p.flags[tostring(POWER)]=true;p.vars[tostring(PASS_VAR)]=1 end)
  on:go(STATION,6,9)
  local man=on.w:object(STATION,0)
  check(man.x==4 and man.z==6,"he waits beside the gate")
  eq(on:var(PASS_VAR),0,"and checks every visit")
  on:walk(STATION,6,7)
  on:press("up")
  check(told(on,587,1,2) and on:flag(ASKED),"no Pass")
  check(on:at(STATION,6,8),"back outside")
  on.messages={}
  on:press("up");on:press("up")
  check(told(on,587,2,3),"he keeps it shorter the second time")
  on.p.inventory[tostring(PASS)]=1
  on.messages={}
  on:press("up");on:press("up")
  check(told(on,587,3,4) and on:at(STATION,6,6),"the Pass opens the gate")
  eq(on:var(PASS_VAR),1,"for this visit")
  saved(on,"past the gate")
  check(on:reaches(STATION,3,3),"to the stairs of the platform")
end

-- 8. Lavender Town's Name Rater, and Daisy, who massages one Pokémon a day.
do
  local date,hour=os.date,12
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour=hour end
    return now
  end
  local r=start(function(p) p.party={p.party[1]};p.party[1].friendship=100 end)
  r.menu=function(_,menu) menu.cursor=1;menu:keypressed("z") end
  r.names.pokemon="Ash"
  visit(r,LAVENDER,5,4,"up")
  eq(r.p.party[1].nickname,"Ash","renamed in Lavender Town")
  visit(r,DAISY,7,6,"left")
  check(told(r,449,0) and r.p.party[1].friendship==100,"no massage at noon")
  hour=15
  visit(r,DAISY,7,6,"left")
  check(told(r,449,1,3,4),"but at three")
  eq(r.p.party[1].friendship,110,"which is worth 10 points")
  visit(r,DAISY,7,6,"left")
  check(told(r,449,5) and r.p.party[1].friendship==110,"once a day")
  os.date=date
end
T.finish()
