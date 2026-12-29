-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/phone_field_test.lua
-- The phone in the game: calls on the Pokégear with their questions, places
-- without reception, what battles set off, Mom's parcels and outbreaks.
local T=require("tests.harness").suite("HeartGold phone in the field")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Calls=require("src.core.game4.Calls")
local Gear=require("src.core.game4.Gear")
local Maps=require("src.core.game4.Maps")
local Phone=require("src.core.game4.field.Phone")
local Profile=require("src.core.game4.Profile")
local Swarm=require("src.core.game4.field.Swarm")
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local check,eq,same=T.check,T.eq,T.same
local function f(id) return tostring(id) end
local function noop() end
Calls.roll=function() return 0 end
-- Monday the 4th of January 2027, noon.
local date=os.date
os.date=function(format)
  if format=="*t" then return {year=2027,month=1,day=4,wday=2,yday=4,hour=12,min=0,sec=0,isdst=false} end
  return (format:gsub("%%(%a)",{Y="2027",m="01",d="04",H="12",M="00"}))
end

local function player(change)
  local p=route33(0,155)
  p.map,p.x,p.z,p.calls=60,692,396,{}
  for id=0,74 do p.contacts[f(id)]=true end
  if change then change(p) end
  return p
end
local function open(p)
  local gear=Gear.new(cart,p,noop)
  gear.fanfares={}
  gear.audio={effect=noop,effectPlaying=function() return false end,stopEffect=noop,
    fanfare=function(_,id) gear.fanfares[#gear.fanfares+1]=id end}
  return gear
end
local function dial(gear,id)
  for i,contact in ipairs(gear.contacts) do if contact==id then gear.cursor=i end end
  if not gear.tuning then gear:keypressed("z") end
  gear:keypressed("z");gear:keypressed("z")
end
-- Presses A until a question or the end.
local function listen(gear)
  for _=1,120 do
    gear:update(0.2)
    if not gear.lines or gear.submenu then return gear.submenu end
    gear:keypressed("z")
  end
  error("The call doesn't end")
end

-- 1. Everybody through the Pokégear.
do
  local gear=open(player())
  eq(#gear.contacts,75,"seventy-five numbers in the list")
  local silent=0
  for id=0,74 do
    dial(gear,id)
    if not gear.lines or #gear.lines==0 then silent=silent+1 end
    if listen(gear) then gear:keypressed("x");listen(gear) end
    if gear.lines then silent=silent+1 end
    check(gear:entry(id).name and gear:entry(id).name~="","number "..id.." has a name")
  end
  eq(silent,0,"everybody can be called, and hangs up")
end

-- 2. Questions.
do
  local p=player(function(q) q.nationalDex=true;q.caught["152"]=true;q.badges=16 end)
  local gear=open(p)
  dial(gear,2)
  eq(listen(gear),"bothDex","Oak asks which Pokédex")
  gear:keypressed("down");gear:keypressed("z")
  local lines=#gear.lines
  check(gear.page<=lines and not gear.submenu,"and goes on")
  eq(listen(gear),nil,"to the end")
  same(gear.fanfares,{1194},"with a jingle for the rating")
  dial(gear,2)
  listen(gear);gear:keypressed("x")
  eq(listen(gear),nil,"B asks for neither")
  same(gear.fanfares,{1194},"and there is no rating")
  -- Janine has time on Mondays by day.
  dial(gear,26)
  eq(listen(gear),"yesNo","Janine asks for a fight")
  gear:keypressed("z");listen(gear)
  check(Calls.seeking(p,26),"yes")
end

-- 3. Reception.
do
  local p=player(function(q) q.map=343 end)
  check(not Maps.all[343].callOut,"no reception in the Safari Zone")
  local gear=open(p)
  dial(gear,10)
  eq(gear.lines[1],gear.text:message(271,37),"nobody can be reached")
  gear:keypressed("z")
  check(gear.lines,"A waits for the clicks")
  for _=1,12 do gear:update(0.2) end
  gear:keypressed("z")
  check(not gear.lines,"then it is over")
end

-- 4. Somebody calls for a chat, and is remembered.
do
  local p=player()
  local gear=open(p)
  gear:receive({contact=11,group=0,among=8,ticks=0})
  check(gear.lines and not gear.dial,"Ralph speaks at once")
  eq(gear.contacts[gear.cursor],11,"and is chosen in the list")
  listen(gear)
  check(not gear.lines,"and hangs up")
  -- Mom calls without a number in the list.
  p.contacts={}
  gear=open(p)
  gear:receive({contact=0,trigger=12,script=27,ticks=0})
  eq(gear.text:message(664,0),Gear.callerName({cart=cart,dialogue=gear.text},0),"it is Mom")
  check(#gear.lines>0,"she has news without a number too")
end

-- 5. After a battle.
do
  local Battle=require("src.core.game4.battle.Battle")
  local new,trainer=Battle.new,Battle.trainer
  local after
  Battle.new=function(_,_,_,_,done) after=done;return {start=noop} end
  Battle.trainer=function(_,_,_,done) after=done;return {start=noop,trainer={}} end
  local r=Run.new(cart,player(function(q) q.savings,q.saveMoney=0,true end))
  local game,p=r.game,r.p
  game.challenge,game.audio.play=nil,noop
  game:challenge("trainer",8,noop)
  p.savings=60000
  after("won")
  eq(p.calls["12"],1,"Mom has bought something")
  check(#Calls.parcels(p)>0 and p.savings<60000,"and paid for it")
  p.box={}
  for i=1,540 do p.box[i]=true end
  game:startBattle(16,3)
  after("ran")
  eq(p.calls["3"],1,"Bill sees the full Boxes")
  Battle.new,Battle.trainer=new,trainer
end

-- 6. Mom's parcels.
do
  -- The deliveryman of a Mart has his own script.
  local r=Run.new(cart,player(function(p) p.map,p.x,p.z=71,3,7 end))
  local marts={}
  for id,row in pairs(Maps) do
    if type(id)=="number" then
      for _,o in ipairs(r.w:allObjects(id)) do if o.script==10202 then marts[#marts+1]={id,o} end end
    end
  end
  check(#marts>0,"there are deliverymen")
  local mart=marts[1]
  local function visit()
    r.p.map,r.p.x,r.p.z,r.p.y=mart[1],mart[2].x,mart[2].z+1,nil
    r:load(r.p)
    return r:shown(mart[2].id)
  end
  check(not visit(),"nobody without a parcel")
  Calls.part(r.p,"mom").queue={{152,3},{26,1}}
  r.p.calls["12"]=1
  check(visit(),"he waits with one")
  local before=r:count(152)
  local o
  for _,other in ipairs(r.w:objects(r.p.map)) do if other.script==10202 then o=other end end
  r.ev:begin(o.script,o);r:drain()
  eq(r:count(152),before+3,"and hands it over")
  same(Calls.parcels(r.p),{{26,1}},"one at a time")
  eq(r.p.calls["12"],nil,"Mom no longer needs to call")
  check(r:continue(),"Continue keeps the other")
end

-- 7. Outbreaks, on the ground they are on.
do
  local wild=require("src.core.game4.battle.Wild")
  local p=player()
  local world=require("src.core.game4.World").new(cart,function() return 1 end)
  world:setPlayer(p)
  local map,species
  for row=0,19 do
    p.swarm={on=true,seed=row,day=p.day}
    local place,kind,sort=Swarm.today(cart,p)
    if kind==0 and Maps[place] and Maps.all[place].matrix==0 then map,species=place,sort;break end
  end
  check(map,"an open Route has one")
  local x,z
  for tz=0,1023 do
    for tx=0,1535 do
      local cell=world:cell(map,tx,tz)
      if cell and cell.map==map and wild.eligible(world:tile(map,tx,tz)) then x,z=tx,tz;break end
    end
    if x then break end
  end
  check(x,"with grass")
  eq((world:encounter(map,x,z,12)),species,"where the Pokémon of the day comes")
  p.swarm.on=nil
  check(world:encounter(map,x,z,12)~=species,"and otherwise doesn't")
end

-- 8. Damaged saves lose only what is damaged.
do
  local function prepared(name,value)
    local p=Profile.new(0,"T")
    p[name]=value
    Profile.prepare(p)
    return p[name]
  end
  local good={seeking={["10"]=true},gifts={["10"]=149},recent={["0"]={11,12}},
    kenji={wait=3,day="20270104"},mom={given={["0"]=true},queue={{152,3}}}}
  same(prepared("phone",good),good,"a good one is kept")
  for i,bad in ipairs({5,{seeking=1},{gifts={["99"]=1}},{recent={["0"]={1,2,3,4,5}}},{mom={queue={1}}},
      {kenji={wait="x"}}}) do eq(prepared("phone",bad),nil,"damaged "..i) end
  eq(prepared("swarm",{on=1}),nil,"a damaged outbreak")
  eq(prepared("phone",nil),nil,"an old save has none")
end
os.date=date

T.finish()
