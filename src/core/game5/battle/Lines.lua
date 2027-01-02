-- Message numbers of battle effects. Bank 14 names a Pokémon and has one
-- line for each side it can be on, bank 15 has lines for the field and, where
-- it names a team, one for each of the two.
local Lines={}

local single={
  afterYou=1134,allySwitch=1137,inLove=327,lovesick=333,immobile=336,bellyDrum=613,newType=896,cursed=1071,
  bond=626,bondTook=629,embargo=727,embargoEnd=730,newAbility=405,centre=670,suppressed=565,grounded=1083,
  tooHeavy=1086,grudge=632,grudged=635,guardSplit=1099,powerSplit=1096,guardSwap=679,powerSwap=676,heartSwap=673,
  powerTrick=773,healingWish=697,lunarDance=694,helping=1044,imprison=586,sealed=589,magicCoat=761,bounced=764,
  identified=369,nightmare=321,nightmareHurt=324,quash=1131,quickGuarded=800,wideGuarded=797,recycle=733,cured=342,
  sketch=691,skillSwap=508,snatch=751,spite=641,stockpile=721,stockpileEnd=724,swapped=682,obtained=685,
  telekinesis=1140,telekinesisEnd=1143,wish=700,ate=776,burnt=1108,foresaw=1074,doom=1077,foretold=1080,
  freed=1125,crashed=902,focusing=616,lostFocus=366,uproar=703,uproaring=715,calmed=718,wokenByNoise=706,
  keptAwake=709,fling=779,rage=532,feint=526,smackedDown=1128,burst=1105,fatigue=360,drained=899,charging=664,
  nimble=1102,healedBy=908,weakened=219,focusBerry=1001,aimBerry=1028,custap=1025,leppa=911,helmet=424,
  eject=414,healedLittle=914,hurtByItem=1038,lifeOrb=1013,whiteHerb=1010,mentalHerb=935,hungOn=1007,sturdy=514,
  sandHurt=396,hailHurt=399,hurt=430,trace=381,kindled=427,badDreams=484,damp=905,unaffected=216,noEffect=210,
  anticipation=436,forewarn=433,frisk=439,pressure=487,moldBreaker=442,teravolt=502,turboblaze=505,
  slowStart=496,slowStartEnd=499,truant=445,mummy=463,pickpocket=460,pickup=490,harvest=475,disabled=592,
}
local double={
  bestow=1111,reflectType=1089,curse=1064,aim=651,rolePlay=619,snatched=754,transform=644,stole=1057,knocked=1050,
  skyDrop=1118,berryHurt=1031,redCard=417,
}
local field={
  aromatherapy=112,healBell=111,gravity=117,gravityEnd=118,magicRoom=180,magicRoomEnd=181,wonderRoom=178,
  wonderRoomEnd=179,naturePower=121,mudSport=115,coins=122,pickedUp=59,failed=71,haze=101,
  rain=85,rainEnd=90,sun=84,sunEnd=89,sand=86,sandEnd=91,hail=87,hailEnd=92,ability=103,
}
local team={luckyChant=144,luckyChantEnd=146,quickGuard=162,wideGuard=160,unnerve=176}

local function side(b,mon)
  if mon==b.hero or b.used and b.used[mon] then return 0 end
  return b.trainer and 2 or 1
end

-- The first side picks the group, the second the line in it.
local function pair(b,mon,other)
  local one,two=side(b,mon),side(b,other)
  return one==0 and two or one==1 and 3+math.min(two,1) or 5+math.min(two,1)
end

-- key is a name from above or the number of a line.
function Lines.text(b,key,mon,...)
  return b:msg(14,(type(key)=="number" and key or assert(single[key],key))+side(b,mon),b:label(mon),...)
end
function Lines.tell(b,key,mon,...) b:say(Lines.text(b,key,mon,...)) end

function Lines.both(b,key,mon,other,...)
  b:say(b:msg(14,assert(double[key],key)+pair(b,mon,other),b:label(mon),b:label(other),...))
end

function Lines.field(b,key,...) b:say(b:msg(15,assert(field[key],key),...)) end

function Lines.team(b,key,mon) b:say(b:msg(15,assert(team[key],key)+(side(b,mon)==0 and 0 or 1))) end

-- An item that raises a stat names itself. Stats count from 1 for Attack.
function Lines.raised(b,mon,item,which,delta)
  b:say(b:msg(14,917+21*math.min(3,delta)+3*(which-1)+side(b,mon),b:label(mon),Lines.item(b,item)),
    {kind="status",target=mon,up=true,changed=true})
end

function Lines.item(b,id) return b:msg(54,id) end
function Lines.move(b,id) return b:msg(203,id) end
function Lines.kind(b,kind) return b:msg(199,kind) end
function Lines.abilityName(b,id) return b:msg(182,id) end

return Lines
