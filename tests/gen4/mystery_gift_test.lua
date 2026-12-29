-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/mystery_gift_test.lua
-- Mystery Gifts: the list that stands in for the shops and the closed server,
-- the Wonder Cards and presents in a save, and the deliveryman in a Poké Mart
-- with the original scripts.
local T=require("tests.harness").suite("HeartGold Mystery Gifts")
local check,eq,same=T.check,T.eq,T.same
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Event=require("tests.gen4.support.event_run")
local EventMons=require("src.core.game4.EventMons")
local MysteryGift=require("src.core.game4.MysteryGift")
local Shiny=require("src.core.game4.battle.Shiny")
local text=require("src.core.game4.Dialogue").new(cart)

-- The list itself.
do
  local font=require("src.core.game4.Font").new(cart,1)
  local ids={}
  for _,gift in ipairs(MysteryGift.list) do
    check(not ids[gift.id] and gift.id<2047,gift.title.." has a mark of its own")
    ids[gift.id]=true
    check(#gift.title<=36+4 and require("src.core.game4.Font").new(cart):width(gift.title)<=164,gift.title.." fits")
    local lines=0
    check((gift.text==nil)==(gift.kind==7),"a card for all but the Egg: "..gift.title)
    for line in ((gift.text or "").."\n"):gmatch("(.-)\n") do
      lines=lines+1
      check(font:width(line)<=224,"on the card: "..line)
    end
    check(lines<=5,gift.title.." fits the card")
    for line in (gift.about.."\n"):gmatch("(.-)\n") do check(font:width(line)<=216,"in the window: "..line) end
    check(type(gift.guess)=="table","says what is a guess")
  end
  local function moves(id)
    local names={}
    for i,move in ipairs(MysteryGift.of(id).moves) do names[i]=text:message(750,move) end
    return table.concat(names," "):upper()
  end
  -- By number, as on the cards: what the species knows, holds and is like.
  local natures={[0]="HARDY",[13]="JOLLY",[3]="ADAMANT",[4]="NAUGHTY",[5]="BOLD",[7]="RELAXED",[10]="TIMID",[19]="RASH",[17]="QUIET",[12]="SERIOUS",[15]="MODEST"}
  local cards={
    [19]={"ARCEUS","JUDGMENT ROAR OF TIME SPACIAL REND SHADOW FORCE","Rowap Berry"},
    [21]={"PICHU","CHARGE VOLT TACKLE ENDEAVOR ENDURE","Everstone","JOLLY",0},
    [62]={"CELEBI","LEAF STORM RECOVER NASTY PLOT HEALING WISH","Jaboca Berry"},
    [65]={"PIKACHU","VOLT TACKLE IRON TAIL QUICK ATTACK THUNDERBOLT","Light Ball","NAUGHTY",0},
    [52]={"EEVEE","IRON TAIL TRUMP CARD FLAIL QUICK ATTACK","Focus Sash","HARDY",0},
    [68]={"CROBAT","HEAT WAVE AIR SLASH SLUDGE BOMB SUPER FANG","Life Orb","TIMID",0},
    [150]={"PIKACHU","VOLT TACKLE SURF TAIL WHIP THUNDER WAVE","Light Ball","HARDY",1},
    [151]={"ELECTIVIRE","THUNDERPUNCH ICE PUNCH CROSS CHOP EARTHQUAKE","Magnet","ADAMANT",0},
    [152]={"MAGMORTAR","FLAMETHROWER PSYCHIC HYPER BEAM SOLARBEAM","Charcoal","MODEST",1},
    [22]={"DARKRAI","DARK VOID DARK PULSE SHADOW BALL DOUBLE TEAM"},
    [23]={"RIOLU","AURA SPHERE SHADOW CLAW BULLET PUNCH DRAIN PUNCH",nil,"SERIOUS",0},
    [182]={"DEOXYS","PSYCHO BOOST LEER WRAP NIGHT SHADE"},
    [183]={"HEATRAN","ERUPTION MAGMA STORM EARTH POWER ANCIENTPOWER",nil,"QUIET"},
    [184]={"SHAYMIN","GROWTH MAGICAL LEAF LEECH SEED SYNTHESIS"},
    [24]={"JIRACHI","WISH CONFUSION REST DRACO METEOR","Liechi Berry"},
    [53]={"MEW","POUND"},
    [59]={"RAIKOU","ZAP CANNON AURA SPHERE EXTREMESPEED WEATHER BALL","Micle Berry","RASH"},
    [60]={"ENTEI","FLARE BLITZ HOWL EXTREMESPEED CRUSH CLAW","Custap Berry","ADAMANT"},
    [61]={"SUICUNE","SHEER COLD AIR SLASH EXTREMESPEED AQUA RING","Rowap Berry","RELAXED"},
  }
  local special,shiny={},{}
  for _,gift in ipairs(MysteryGift.list) do
    special[#special+1]=MysteryGift.special(gift) and gift.id or nil
    if gift.kind==1 then
      local card=cards[gift.id]
      same({text:message(237,gift.species),moves(gift.id),gift.item and text:message(222,gift.item),gift.pid and natures[gift.pid%25]},
        {card[1],card[2],card[3],card[4]},gift.title)
      if gift.pid then
        eq(Shiny.check(gift.otSecret*65536+gift.otId,gift.pid),gift.shiny==true,gift.title.." has its colours from its number")
        if card[5] then eq(require("src.core.game4.Identity").gender(cart,gift.species,gift.pid),card[5],gift.title.." has its gender") end
      else check(not gift.shiny,gift.title.." is never shiny") end
      if gift.shiny then shiny[#shiny+1]=gift.id end
    end
  end
  same(special,{},"no American card says a year or a film")
  same(shiny,{21,52,59,60,61},"the shiny ones")
  eq(MysteryGift.special({kind=1,place=65}),true,"one of 2010 would come with the big show")
end

local function fresh() return {trainerId=1,party={},vars={},inventory={},name="Ethan",map=60} end
local function ids(list) local out={} for i,gift in ipairs(list) do out[i]=gift.id end return out end

if not Event.hooked() then
  print("The save and the scripts wait for the shared files (branch requests)")
  T.finish()
  return
end

-- Each once, and as many as fit.
local ARCEUS,PICHU,CELEBI,SHOP,EGG,STONE,JIRACHI,MEW=19,21,62,65,2001,54,24,53
do
  local p=fresh()
  same(ids(MysteryGift.offers(p,"wireless",MysteryGift.list)),{19,21,62,65,52,68,150,151,152},"in shops")
  same(ids(MysteryGift.offers(p,"friend",MysteryGift.list)),{2001,22,23,182,183,184},"from Pokémon Ranger games")
  eq(#MysteryGift.offers(p,"wfc",MysteryGift.list),21,"all of them over the server")
  same(MysteryGift.offers(p,"wfc",{}),{},"nothing when the server has nothing on")
  eq(MysteryGift.hasCard(p),false,"no card at first")
  eq(MysteryGift.next(p),nil,"and nothing to fetch")
  same({MysteryGift.receive(p,MysteryGift.of(CELEBI)),MysteryGift.receive(p,MysteryGift.of(STONE)),
    MysteryGift.receive(p,MysteryGift.of(ARCEUS))},{1,2,3},"three cards")
  eq(MysteryGift.refusal(p,MysteryGift.of(CELEBI)),23,"only once")
  eq(MysteryGift.refusal(p,MysteryGift.of(PICHU)),26,"no room for a fourth card")
  eq(MysteryGift.receive(p,MysteryGift.of(PICHU)),false,"so it doesn't come")
  -- The Egg has no card, so it needs no room for one.
  eq(MysteryGift.receive(p,MysteryGift.of(EGG)),0,"the Egg comes all the same")
  same({p.mysteryGift.gifts["4"].id,p.mysteryGift.gifts["4"].card},{EGG},"without a card")
  eq(MysteryGift.refusal(p,MysteryGift.of(EGG)),23,"once as well")
  p.mysteryGift.gifts["4"]=nil
  same(ids(MysteryGift.offers(p,"wireless",MysteryGift.list)),{21,65,52,68,150,151,152},"what came isn't offered again")
  eq(MysteryGift.next(p).id,CELEBI,"the first is fetched first")
  local set={}
  local function var(id,value) set[id]=value end
  eq(MysteryGift.waiting(p,1),true,"it waits")
  MysteryGift.give(cart,p,1,var)
  eq(MysteryGift.waiting(p,1),false,"and then no more")
  eq(MysteryGift.next(p).id,STONE,"the next one")
  -- A card that is thrown away late leaves the mark, an early one takes it.
  MysteryGift.trash(p,1)
  MysteryGift.trash(p,3)
  same(ids(MysteryGift.offers(p,"wireless",MysteryGift.list)),{19,21,65,52,68,150,151,152},"Arceus can come again, Celebi can't")
  eq(MysteryGift.receive(p,MysteryGift.of(PICHU)),1,"the first free slot")
  same({MysteryGift.next(p).id,select(2,MysteryGift.next(p))},{PICHU,1},"also of the presents")
  -- Presents of cards that are gone fill the eight slots.
  local mine=p.mysteryGift
  mine.cards={}
  for slot=1,8 do mine.gifts[tostring(slot)]={id=STONE} end
  eq(MysteryGift.refusal(p,MysteryGift.of(SHOP)),22,"the deliveryman is overloaded")
  -- One from a later version is kept and passed over.
  mine.gifts={["1"]={id=77},["2"]={id=JIRACHI}}
  mine.cards={["1"]={id=77}}
  same({MysteryGift.next(p).id,MysteryGift.hasCard(p)},{JIRACHI,false},"an unknown one is passed over")
  -- One that only the server knows stays whole in the save.
  p=fresh()
  local new={id=900,route="wfc",kind=1,species=152,level=5,ot="G1R",otId=1,otSecret=2,otGender=1,moves={33},friendship=70,
    title="A NEW ONE",about="New.",text="New."}
  same(ids(MysteryGift.offers(p,"wfc",{new,{id=901},{id=902,kind=3,route="wfc",title="x",about="x",text="x",item=9999}})),{900},
    "what can't be handed over isn't offered")
  MysteryGift.receive(p,new)
  new.title="CHANGED"
  eq(select(2,MysteryGift.card(p,1)).title,"A NEW ONE","its card stays")
  eq(MysteryGift.mon(cart,p,(MysteryGift.next(p))).otGender,1,"with its Trainer")
  MysteryGift.give(cart,p,1,function() end)
  same({p.party[1].species,p.party[1].ot},{152,"G1R"},"and is handed over")
  local Profile=require("src.core.game4.Profile")
  check(Profile.fields.mysteryGift.valid(p.mysteryGift),"the save takes it")
end

-- What is handed over, and what the scenes ask for.
do
  local p=fresh()
  local set={}
  local function var(id,value) set[id]=value;p.vars[tostring(id)]=value end
  local function fetch(id)
    MysteryGift.receive(p,MysteryGift.of(id))
    return MysteryGift.give(cart,p,1,var)
  end
  local events={[ARCEUS]=2,[PICHU]=0,[CELEBI]=3}
  for i,id in ipairs({ARCEUS,PICHU,CELEBI}) do
    fetch(id)
    local mon,gift=p.party[i],MysteryGift.of(id)
    check(EventMons.trigger(p,events[id],i-1),gift.title.." sets its scene off")
    same({mon.level,mon.ball,mon.ot,mon.otId,mon.fateful,mon.metLocation,mon.metLevel,mon.ribbons},
      {gift.level,16,gift.ot,gift.otId,true,3060,gift.level,{["78"]=true}},gift.title)
    check(mon.hp>0 and mon.hp==mon.maxHp,"in good health")
  end
  eq(set[0x404C],1,"Arceus leaves its mark")
  eq(p.caught["251"],true,"it is in the Pokédex")
  MysteryGift.trash(p,1)
  fetch(STONE)
  same({set[0x4043],p.inventory["536"]},{0x06F2,1},"the stone and the key to its scene")
  MysteryGift.trash(p,1)
  fetch(MEW)
  same({p.party[4].moves,p.party[4].ribbons,p.party[4].metLocation},{{1},{["79"]=true},3073},"Mew has another ribbon")
  -- All of them, as the card says, in the party, in battle and on the Memo.
  local Memo,Roster=require("src.core.game4.summary.Memo"),require("src.core.game4.battle.Roster")
  for _,gift in ipairs(MysteryGift.list) do
    p=fresh()
    if gift.kind==1 then
      for seed=1,gift.pid and 1 or 20 do
        math.randomseed(seed)
        p.party[1]=nil
        EventMons.join(cart,p,MysteryGift.mon(cart,p,gift))
        eq(Shiny.of(p,p.party[1]),gift.shiny==true,gift.title.." has its colours")
      end
      local mon=p.party[1]
      eq(Shiny.of(p,Roster.mon(cart,mon)),gift.shiny==true,"in battle too")
      same({mon.friendship,mon.item,mon.ball},{gift.friendship,gift.item,gift.ball or 16},gift.title.." is as given")
      eq(Memo.lines(text,p,mon)[2][2]:gsub("\4%d",""):match("\n(.-)\n"),
        gift.route=="friend" and "Pokémon Ranger" or gift.id==MEW and "Wi-Fi Gift" or gift.place==0 and "Lovely place" or "Pokémon Event",gift.title.." says where")
      if gift.id==52 then eq(Roster.mon(cart,mon).ability,91,"an Eevee with Adaptability") end
    end
  end
  -- Its hidden half stays in the save and in the Hall of Fame.
  p=fresh()
  p.party[1]=nil
  EventMons.join(cart,p,MysteryGift.mon(cart,p,MysteryGift.of(59)))
  require("src.core.game4.HallOfFame").add(p)
  local kept=p.hallOfFame.teams[1].mons[1]
  eq(Shiny.of(p,kept),true,"a shiny Raikou in the Hall of Fame")
end

-- The Egg from Pokémon Ranger: a fateful one that never hatches shiny.
do
  local Egg=require("src.core.game4.field.Egg")
  local Memo=require("src.core.game4.summary.Memo")
  local p=fresh()
  MysteryGift.receive(p,MysteryGift.of(EGG))
  MysteryGift.give(cart,p,1,function() end)
  local egg=p.party[1]
  same({egg.species,egg.egg,egg.fateful,egg.eggLocation,egg.ball,egg.moves,egg.ot,p.caught and p.caught["490"]},
    {490,true,true,3001,4,{294,145,346}},"an Egg of Manaphy")
  check(Memo.lines(text,p,egg)[1][2]:find("Ranger"),"from a Ranger: "..Memo.lines(text,p,egg)[1][2])
  egg.pid=Shiny.personality(p.trainerId)
  local old=egg.pid
  check(Shiny.of(p,egg),"it would be shiny")
  Egg.open(cart,p,egg)
  check(egg.pid~=old and not Shiny.of(p,egg),"but its number rolls on")
  same({egg.level,egg.egg,egg.fateful,p.caught["490"]},{1,nil,true,true},"a Manaphy")
  local other={species=490,egg=true,eggCycles=0,pid=old,eggLocation=2000,moves={294},ball=4,level=1}
  p.party[2]=other
  Egg.open(cart,p,other)
  eq(other.pid,old,"others keep theirs")
end

-- The deliveryman in the Mart of Cherrygrove City.
local MART,MAN,MOM=68,5,4
do
  local r=Event.start(cart,{Event.mon(cart,155,20)},MART,2,9,"up",{flags={[679]=false}})
  eq(r:shown(MAN),false,"nobody without a present")
  check(r:flag(679) and r:flag(680),"both stay away")
  MysteryGift.receive(r.p,MysteryGift.of(CELEBI))
  r:go(MART,2,9)
  eq(r:shown(MAN),true,"he comes with one")
  eq(r:shown(MOM),false,"and not the other")
  check(r:continue(),"saves and continues")
  r:said()
  local hour=os.date
  os.date=function(format,time) local t=hour(format,time) if format=="*t" and not time then t.hour=8 end return t end
  local heard
  r.game.audio.fanfare=function(_,id) heard=id end
  r:talk("up")
  eq(r:said(),"209/0 209/7 209/20","in the morning")
  eq(heard,1185,"with a fanfare")
  eq(r.messages["209/7"]:gsub("%s+"," "):gsub(" $",""),"Tester received a CELEBI!","who it is")
  same({#r.p.party,r.p.party[2].species,r.p.party[2].ot},{2,251,"WIN2011"},"a Celebi")
  r:talk("up")
  eq(r:said(),"209/3","nothing else")
  r:go(MART,2,9)
  eq(r:shown(MAN),false,"and next time he is gone")

  -- A full party, and a stone that there is already.
  os.date=function(format,time) local t=hour(format,time) if format=="*t" and not time then t.hour=12 end return t end
  while #r.p.party<6 do r.p.party[#r.p.party+1]=Event.mon(cart,16,5) end
  require("src.core.game4.battle.Roster").prepare(cart,r.p)
  MysteryGift.receive(r.p,MysteryGift.of(PICHU))
  MysteryGift.receive(r.p,MysteryGift.of(STONE))
  r:go(MART,2,9)
  r:said()
  r:talk("up")
  eq(r:said(),"209/1 209/4","by day, with a full party")
  eq(MysteryGift.waiting(r.p,2),true,"it still waits")
  table.remove(r.p.party)
  os.date=function(format,time) local t=hour(format,time) if format=="*t" and not time then t.hour=22 end return t end
  r:talk("up")
  eq(r:said(),"209/2 209/7 209/20","at night")
  r:talk("up")
  eq(r:said(),"209/2 209/9 209/20","the stone")
  same({r:count(536),r:var(0x4043)},{1,0x06F2},"in the Bag")
  r.p.mysteryGift.gifts={["4"]={id=STONE}}
  r:talk("up")
  eq(r:said(),"209/2 209/5","no second one")
  -- The Egg of the Rangers has words of its own.
  r.p.mysteryGift.gifts={["1"]={id=EGG}}
  while #r.p.party<6 do r.p.party[#r.p.party+1]=Event.mon(cart,16,5) end
  require("src.core.game4.battle.Roster").prepare(cart,r.p)
  r:talk("up")
  eq(r:said(),"209/2 209/4","no room for an Egg")
  table.remove(r.p.party)
  r:talk("up")
  eq(r:said(),"209/2 209/13 209/20","the Egg")
  same({r.p.party[6].species,r.p.party[6].egg},{490,true},"in the party")
  check(r:continue(),"and saves again")
  os.date=hour
end

T.finish()
