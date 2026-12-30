love=require("tests.love_stub")
local T=require("tests.harness").suite("Black identities")
local bit=require("bit")
local Rng=require("src.core.game5.Rng")
local Identity=require("src.core.game5.Identity")
local Profile=require("src.core.game5.Profile")

-- 0x123456789abcdef0 * 0x5d588b656c078965 + 0x269ec3, upper word.
Rng.seed(0xdef0,0x9abc,0x5678,0x1234)
local ffi=require("ffi")
local s=0x123456789abcdef0ULL
local same=true
for i=1,2000 do
  s=s*0x5d588b656c078965ULL+0x269ec3ULL
  local high=tonumber(s/4294967296ULL)
  local range=({0,25,65535,4294967295})[i%4+1]
  local want=range==0 and high or tonumber(ffi.cast("uint64_t",high)*range/4294967296ULL)
  same=same and Rng.random(range)==want
end
T.check(same,"the cartridge's 64-bit sequence")

local owner=0x1234*65536+0x5678
local function low(pid) return pid%256 end
local fine={never=true,always=true,male=true,female=true,fixed=true,bit=true}
for i=1,3000 do
  local a=Identity.roll(owner,127,2,2,0)
  fine.never=fine.never and not Identity.sparkles(owner,a)
  local ability=i%2
  local b=Identity.roll(owner,127,i%4<2 and 0 or 1,ability,1)
  fine.always=fine.always and Identity.sparkles(owner,b) and math.floor(b/65536)%2==ability
  fine.male=fine.male and low(Identity.roll(owner,31,0,2,2))>=31
  fine.female=fine.female and low(Identity.roll(owner,31,1,2,2))<31
  local free=Identity.roll(owner,255,0,1,2)
  fine.fixed=fine.fixed and low(free)>=8
  fine.bit=fine.bit and math.floor(free/65536)%2==1
end
for name,ok in pairs(fine) do T.check(ok,"roll: "..name) end

local pair={abilities={1,2,3}}
T.eq(Identity.slot(pair,0x10000),2,"second Ability from bit 16")
T.eq(Identity.slot(pair,0),1,"first Ability")
T.eq(Identity.slot(pair,0,true),3,"hidden Ability")
T.eq(Identity.slot({abilities={1,0,0}},0x10000),1,"only one Ability")

T.check(Identity.exchange(owner,127,1)%256==126 and Identity.exchange(owner,127,0)%256==127,"a trade's gender")
T.check(not Identity.sparkles(owner,Identity.exchange(owner,127,0)),"a trade never sparkles")

local p=Profile.new()
T.check(p.secretId and p.secretId>=0 and p.secretId<65536,"a new trainer has a hidden number")
p.trainerId,p.secretId=7,9
T.check(Identity.own(p,{}) and Identity.own(p,{otId=7}) and Identity.own(p,{otId=7,otSecret=9}),"own Pokémon")
T.check(not Identity.own(p,{otId=7,otSecret=8}) and not Identity.own(p,{otId=9*65536+7}),"someone else's")

local data={personal=function() return {genderRatio=127,abilities={1,2,0}} end}
for _=1,200 do
  for _,old in ipairs({{id=495,gender=1,abilitySlot=2,shiny=true},{id=495,gender=0},{id=495,gender=1,otId=0x30007}}) do
    Identity.prepare(data,p,old)
    local first=old.pid
    fine.old=fine.old~=false and (low(first)<127)==(old.gender==1) and Identity.slot(pair,first)==(old.abilitySlot or 1)
      and Identity.sparkles(Identity.origin(p,old),first)==(old.shiny==true)
    Identity.prepare(data,p,old)
    fine.again=fine.again~=false and old.pid==first
  end
end
T.check(fine.old,"an older record keeps gender, Ability and colours")
T.check(fine.again,"and its number afterwards")

local path=os.getenv("BLACK_ROM")
if not path then return T.finish() end
require("src.core.GameVersion").set("black")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local b=require("src.core.game5.Battle").new(cart)
local Progression=require("src.core.game5.Progression")
local Breeding=require("src.core.game5.Breeding")
p.name,p.balls="Test",3
p.party={b:mon(504,30)}
p.party[1].abilitySlot=1

local second,parity,odds=0,true,0
for _=1,2000 do
  local mon=Identity.wild(b,p,504,5)
  if mon.abilitySlot==2 then second=second+1 end
  parity=parity and (mon.pid>=2147483648)==(bit.band(bit.bxor(mon.pid%65536,7,9),1)==1)
    and (mon.gender==1)==(low(mon.pid)<b.data:personal(504).genderRatio) and b.data:valid(mon)
  if mon.shiny~=(Identity.sparkles(9*65536+7,mon.pid) or nil) then odds=odds+1 end
end
T.check(second>850 and second<1150,"half of them have the second Ability: "..second)
T.check(parity,"highest bit, gender and record")
T.eq(odds,0,"colours follow the number")

local function count(id,lead,test,o)
  p.party[1]=lead
  local n=0
  for _=1,1000 do if test(Identity.wild(b,p,id,20,nil,o)) then n=n+1 end end
  return n
end
local plain=b:mon(504,30)
plain.abilitySlot,plain.gender=1,0
local snorlax=count(143,plain,function(mon) return mon.item==234 end)
T.eq(snorlax,1000,"Snorlax always holds Leftovers")
T.eq(count(143,plain,function(mon) return mon.item end,{bare=true}),0,"unless the script says nothing")
local sync=b:mon(280,30)
sync.abilitySlot,sync.nature=1,3
local n=count(504,sync,function(mon) return mon.nature==3 end)
T.check(n>450 and n<590,"Synchronize: "..n)
local charm=b:mon(35,30)
charm.abilitySlot,charm.gender=1,1
n=count(504,charm,function(mon) return mon.gender==0 end)
T.check(n>780 and n<890,"Cute Charm: "..n)
T.eq(count(504,plain,function(mon) return mon.shiny end,{plain=true}),0,"never shiny on request")

local deer=b:mon(585,40,nil,2)
Progression.evolve(b.data,p,deer,{level=true})
T.check(deer.id==586 and deer.form==2,"Deerling keeps its season")
local nincada=b:mon(290,20)
nincada.evs,nincada.item,nincada.nickname={1,2,3,4,5,6},5,"BUG"
p.party={nincada}
Progression.evolve(b.data,p,nincada,{level=true})
local shell=p.party[2]
T.check(nincada.id==291 and shell and shell.id==292,"Shedinja appears")
T.same({shell.pid,shell.ivs,shell.evs,shell.nature,shell.hp,shell.maxHp,shell.ball},
  {nincada.pid,nincada.ivs,nincada.evs,nincada.nature,1,1,4},"as a copy")
T.check(not shell.item and not shell.nickname and not shell.gender and shell.ivs~=nincada.ivs,"with nothing in hand")
T.check(b.data:valid(shell) and b.data:valid(nincada) and b.data:valid(deer),"all can be saved")

local blue=Identity.wild(b,p,550,20,1,{plain=true})
T.eq(require("src.core.game5.battle.Gear").ability(b,blue),b.data:personal(550).abilities[blue.abilitySlot],
  "a blue Basculin has the Ability of a red one")
local a,c=b:mon(504,20),b:mon(504,20)
a.gender,c.gender=1,0
local egg=Breeding.create(b.data,a,c,p)
T.check(egg.abilitySlot==Identity.slot(b.data:personal(504),egg.pid),"its Ability follows its number")
T.check(egg.pid and egg.eggLocation==60002 and egg.eggOn and b.data:valid(egg),"an egg knows where it came from")
egg.otId,egg.otSecret,egg.otName=1,2,"ELSE"
Breeding.hatch(b.data,p,egg)
T.check(not egg.otId and not egg.otSecret and not egg.otName and egg.metLevel==1 and egg.metOn,"it hatches as the player's")
return T.finish()
