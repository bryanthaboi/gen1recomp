-- Shiny Pokémon: who is one, and the colours read from the cartridge.
--   HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/shiny_test.lua
local T=require("tests.harness").suite("HeartGold shiny Pokémon")
love=love or {graphics={},image={},filesystem={},timer={},audio={},sound={},math={random=math.random}}
local Shiny=require("src.core.game4.battle.Shiny")
local check,eq=T.check,T.eq

-- ---- the rule

check(Shiny.check(0,0) and Shiny.check(0,7) and not Shiny.check(0,8),"fewer than eight")
check(Shiny.check(0x12340000,0x1234) and Shiny.check(0xFFFFFFFF,0x80008007),"all four halves count")
check(not Shiny.check(0x8000,0x00000000) and Shiny.check(0x8000,0x80000000),"the upper half of the personality")
do
  -- Every pair of halves that differs in the lowest three bits only.
  local count=0
  for low=0,65535 do if Shiny.check(23516,0x4321*65536+low) then count=count+1 end end
  eq(count,8,"8 in 65536")
  local p={trainerId=23516}
  local pid=Shiny.personality(23516)
  eq(Shiny.of(p,{pid=pid}),true,"the player's own")
  eq(Shiny.of(p,{pid=pid,otId=23516+8}),false,"someone else's")
  eq(Shiny.of(p,{pid=pid,shiny=false}),false,"one that never is")
  eq(Shiny.of(p,{}),false,"without a personality")
  eq(Shiny.of(p,nil),false,"nobody")
end

-- ---- a personality made to be shiny (GenerateShinyPersonality)

do
  math.randomseed(12)
  local bad,natures,halves=0,{},{}
  for _=1,4000 do
    local id=math.random(0,65535)*(math.random(2)==1 and 1 or 65537)
    local pid=Shiny.personality(id)
    if pid%1~=0 or pid<0 or pid>=2^32 or not Shiny.check(id,pid) then bad=bad+1 end
    natures[pid%25],halves[math.floor(pid/2^29)]=true,true
  end
  eq(bad,0,"always shiny, whoever the Trainer is")
  local n=0
  for _ in pairs(natures) do n=n+1 end
  eq(n,25,"with every nature")
  n=0
  for _ in pairs(halves) do n=n+1 end
  eq(n,8,"and any upper bits")
  -- The rolls in order: two of 0 to 7, then thirteen coins.
  local rolls={}
  Shiny.personality(0xFFF8,function(a,b) rolls[#rolls+1]=a..","..b;return b end)
  eq(table.concat(rolls," "),"0,7 0,7"..(" 0,1"):rep(13),"rolls")
  eq(Shiny.personality(0xFFF8,function(_,b) return b end),0x0007FFFF,"heads puts a bit that differs below")
  eq(Shiny.personality(0xFFF8,function(a) return a end),0xFFF80000,"tails above")
  eq(Shiny.personality(0,function(_,b) return b end),0xFFFFFFFF,"one that agrees goes into both")
end

local path=os.getenv("HEARTGOLD_ROM")
if not path then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()

-- ---- who is in front of a wild one that has to be shiny

do
  local Abilities=require("src.core.game4.battle.Abilities")
  local Identity=require("src.core.game4.Identity")
  local function tally(lead,species)
    local p={trainerId=23516,party={lead}}
    local found={shiny=0,[0]=0,[1]=0,[2]=0,nature=0}
    for _=1,600 do
      local id=Shiny.identity(cart,p,species)
      if Shiny.of(p,id) then found.shiny=found.shiny+1 end
      eq(id.gender,Identity.gender(cart,species,id.pid),"gender follows")
      found[id.gender]=found[id.gender]+1
      if lead and lead.pid and id.pid%25==lead.pid%25 then found.nature=found.nature+1 end
      if #id.ivs~=6 then found.shiny=-1 end
    end
    return found
  end
  local function near(got,share,label) check(math.abs(got/600-share)<.08,label..": "..got.." of 600") end
  local plain=tally({species=155,level=5,pid=77,moves={33}},130)
  eq(plain.shiny,600,"Gyarados is shiny every time")
  near(plain[1],.5,"half are female")
  near(plain.nature,.04,"any nature")
  -- Skitty: Cute Charm. A female one draws males 2 times in 3, else half.
  local charm={species=300,level=5,pid=0,gender=1,ability=Abilities.CUTE_CHARM,moves={33}}
  local met=tally(charm,130)
  eq(met.shiny,600,"with Cute Charm too")
  near(met[0],2/3+1/6,"Cute Charm draws the other gender")
  eq(tally(charm,132)[2],600,"nothing to choose for Ditto")
  charm.egg=true
  near(tally(charm,130)[0],.5,"an Egg has no Ability")
  local sync=tally({species=280,level=5,pid=77,ability=Abilities.SYNCHRONIZE,moves={33}},130)
  eq(sync.shiny,600,"with Synchronize too")
  near(sync.nature,.52,"Synchronize gives its nature every other time")
end

-- ---- in-game trades never are (npc_trade.c asserts it)

do
  local Loan=require("src.core.game4.field.Loan")
  local dialogue=require("src.core.game4.Dialogue").new(cart)
  local n=0
  for i=0,12 do
    local ok,mon=pcall(Loan.record,cart,dialogue,i)
    if ok then
      n=n+1
      check(not Shiny.of({trainerId=mon.otId},mon),"trade "..i)
    end
  end
  check(n>=8,n.." traded Pokémon")
end

-- ---- colours

do
  local Portrait=require("src.core.game4.battle.Portrait")
  local same,shape={},0
  -- The real pictures of Burmy, Wormadam, Shellos and Gastrodon are kept with
  -- the forms, which the port doesn't read yet.
  local forms={[412]=true,[413]=true,[422]=true,[423]=true}
  for species=1,493 do
    for back=0,1 do
      local a=Portrait.decode(cart,species,back==1,false)
      local b=Portrait.decode(cart,species,back==1,false,nil,nil,true)
      if a==b and not forms[species] then same[#same+1]=species end
      for i=4,#a,4*101 do if a:byte(i)~=b:byte(i) then shape=shape+1 end end
    end
  end
  T.same(same,{},"every species has other colours")
  eq(shape,0,"on the same picture")
  -- The Gyarados of the lake is red, the usual one blue.
  local function tone(shiny)
    local px,r,b=Portrait.decode(cart,130,false,false,nil,nil,shiny),0,0
    for i=1,#px,4 do
      if px:byte(i+3)>0 then r,b=r+px:byte(i),b+px:byte(i+2) end
    end
    return r-b
  end
  check(tone(false)<0 and tone(true)>0,"Gyarados turns from blue to red")
end

do
  local Actors=require("src.core.game4.Actors")
  local actors=Actors.new(cart)
  local same={}
  for species=1,493 do
    local id=Actors.follower(species)
    local a,b=actors:frame(id,"down",0),actors:frame(id,"down",0,nil,true)
    if a.rgba==b.rgba or a.width~=b.width then same[#same+1]=species end
    eq(actors:frame(id,"down",0),a,"and back again")
  end
  T.same(same,{},"every partner has other colours")
  eq(actors:frame(0,"down",0,nil,true),actors:frame(0,"down",0),"people have none")
end

-- ---- music

do
  local Theme=require("src.core.game4.battle.Theme")
  local Maps=require("src.core.game4.Maps")
  local johto,kanto
  for id,row in pairs(Maps.all) do
    if row.kanto and row.kind==2 then kanto=kanto or id elseif Maps[id] and not row.kanto then johto=johto or id end
  end
  local open=Maps[kanto]
  Maps[kanto]=Maps.all[kanto]
  local p={map=johto,flags={}}
  T.same({Theme.wild(p,130),Theme.wild(p,185),Theme.wild(p,243),Theme.wild(p,244),Theme.wild(p,245),Theme.wild(p,249),
    Theme.wild(p,250),Theme.wild(p,150),Theme.wild(p,381),Theme.wild(p,384)},
    {"wild","wild",1123,1122,1121,1133,1132,1125,1125,1174},"themes")
  p.map=kanto
  T.same({Theme.wild(p,16),Theme.here(p,1117)},{"wild",1117},"Kanto before Vermilion City")
  p.flags[tostring(0x9B5)]=true
  T.same({Theme.wild(p,16),Theme.here(p,1117),Theme.here(p,1118),Theme.wild(p,250)},{1125,1126,1118,1132},"and after")
  p.map=johto
  T.same({Theme.wild(p,16),Theme.here(p,1117)},{"wild",1117},"Johto stays the same")
  Maps[kanto]=open
end
T.finish()
