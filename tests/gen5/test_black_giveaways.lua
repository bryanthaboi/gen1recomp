-- Which party members and tickets the giveaway scenes accept.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black giveaway checks")
local C=require("src.core.game5.script.Commands")
local Giveaways=require("src.core.game5.script.Giveaways")
local function yes(value,name) T.eq(value and true or false,true,name) end

local function ask(p,op,args)
  local at,out=0,{}
  local function word() at=at+1 return args[at] end
  C[op]({g={player=p},word=word,value=word,write=function(_,id,n) out[id]=n end})
  return out
end
local function found(mon,species,strict)
  local out=ask({party={{id=495,moves={}},mon}},0x220,{species,strict and 1 or 0,0x8020,0x8010})
  return out[0x8010]==1 and out[0x8020]==1
end

local celebi={id=251,moves={{id=1}},fateful=true,metLocation=30010}
yes(found(celebi,251),"event Celebi")
celebi.shiny=true
yes(not found(celebi,251),"a shiny Celebi is not from the event")
celebi.shiny,celebi.metLocation=nil,30012
yes(not found(celebi,251),"Celebi from elsewhere")
celebi.metLocation=30010
ask({party={celebi}},0x228,{251,0})
T.eq(celebi.metLocation,30011,"the scene marks Celebi")
yes(not found(celebi,251),"Celebi's scene plays once")
local entei={id=244,moves={{id=1}},fateful=true,metLocation=30012,shiny=true}
yes(found(entei,244),"shiny Entei")
entei.fateful=nil
yes(not found(entei,244),"Entei without a fateful encounter")
local keldeo={id=647,moves={{id=1}},fateful=true}
yes(found(keldeo,647,true),"Keldeo before Secret Sword")
keldeo.moves[2]={id=548}
yes(not found(keldeo,647,true),"Keldeo that knows Secret Sword")
yes(found({id=649,moves={{id=1}},fateful=true},649),"Genesect")
yes(not found({id=649,moves={{id=1}},fateful=true,egg=true},649),"an Egg")

local p={party={}}
T.eq(ask(p,0x229,{1,0x8010})[0x8010],0,"no Liberty Pass ticket")
Giveaways.admit(p,"liberty")
T.eq(ask(p,0x229,{1,0x8010})[0x8010],1,"Liberty Pass ticket")
T.eq(ask(p,0x229,{0,0x8010})[0x8010],0,"Lock Capsule ticket is separate")
yes(Giveaways.valid(p.services.tickets),"saved tickets")
yes(not Giveaways.valid({other=true}),"unknown ticket refused")
T.finish()
