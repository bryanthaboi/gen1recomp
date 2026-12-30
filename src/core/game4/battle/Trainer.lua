local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Cells = require("src.import.gen5.Cells")
local Animation = require("src.import.gen5.Animation")
local Rules = require("src.core.game4.battle.Rules")
local Stats = require("src.core.game4.battle.Stats")
local BallCapsules = require("src.core.game4.BallCapsules")
local DSHooks = require("src.mods.DSHooks")
local Trainer = {}

-- sPrizeMoneyTbl factors (asm/overlay_12_battle_command.s). Class 2
-- (Youngster) is also the original fallback.
local prize = {
  [0]=0,[1]=0,[2]=4,[3]=4,[4]=4,[5]=4,[6]=4,[7]=8,[8]=4,[9]=8,[10]=4,[11]=8,
  [12]=8,[13]=8,[14]=6,[15]=12,[16]=12,[17]=12,[18]=4,[19]=8,[20]=16,[21]=16,[22]=2,[23]=16,
  [24]=15,[25]=15,[26]=8,[27]=20,[28]=2,[29]=8,[30]=8,[31]=8,[32]=40,[33]=40,[34]=50,[35]=50,
  [36]=14,[37]=16,[38]=10,[39]=15,[40]=15,[41]=12,[42]=4,[43]=4,[44]=1,[45]=1,[46]=8,[47]=30,
  [48]=12,[49]=8,[50]=8,[51]=30,[52]=6,[53]=15,[54]=15,[55]=10,[56]=8,[57]=6,[58]=6,[59]=10,
  [60]=5,[61]=5,[62]=10,[63]=4,[64]=8,[65]=4,[66]=30,[67]=30,[68]=16,[69]=8,[70]=30,[71]=10,
  [72]=30,[73]=30,[74]=30,[75]=30,[76]=30,[77]=12,[78]=12,[79]=12,[80]=8,[81]=8,[82]=12,[83]=8,
  [84]=10,[85]=18,[86]=50,[87]=30,[88]=30,[89]=30,[90]=30,[91]=30,[92]=30,[93]=30,[94]=30,[95]=25,
  [96]=25,[97]=0,[98]=30,[99]=0,[100]=0,[101]=0,[102]=0,[103]=30,[104]=30,[105]=30,[106]=30,[107]=30,
  [108]=30,[109]=50,[110]=40,[111]=30,[112]=30,[113]=8,[114]=20,[115]=8,[116]=20,[117]=10,[118]=10,[119]=25,
  [120]=30,[121]=30,[122]=16,[123]=0,[124]=45,[125]=0,[126]=0,[127]=0,[128]=0,
}
-- Female classes from sTrainerGenders (src/trainer_data.c). Species with an
-- even gender split take their trainer's gender; others take the more common one.
local women = {
  [1]=true,[3]=true,[5]=true,[7]=true,[8]=true,[10]=true,[13]=true,[17]=true,[18]=true,[21]=true,
  [22]=true,[25]=true,[26]=true,[30]=true,[33]=true,[35]=true,[36]=true,[40]=true,[43]=true,[45]=true,
  [47]=true,[50]=true,[54]=true,[56]=true,[61]=true,[62]=true,[67]=true,[70]=true,[74]=true,[76]=true,
  [77]=true,[80]=true,[82]=true,[84]=true,[85]=true,[87]=true,[88]=true,[90]=true,[92]=true,[94]=true,
  [96]=true,[99]=true,[101]=true,[103]=true,[105]=true,[106]=true,[107]=true,[114]=true,[126]=true,
}
-- sTrainerBattleIntroParams / sBattleIntroEffectsAndMusic (battle_intro_config.c).
local battleThemes = {
  [23]=1119,[119]=1119, -- Rival, Passerby (SEQ_GS_VS_RIVAL)
  [55]=1120,[62]=1120,[114]=1120,[116]=1120,[117]=1120,[118]=1120,[124]=1120, -- Team Rocket / Executives / Boss
  [66]=1118,[67]=1118,[70]=1118,[72]=1118,[73]=1118,[74]=1118,[75]=1118,[76]=1118, -- Johto Gym Leaders
  [87]=1118,[88]=1118,[89]=1118,[112]=1118, -- Elite Four
  [86]=1124,[109]=1124, -- Champion, Red (SEQ_GS_VS_CHAMP)
  [98]=1127,[103]=1127,[104]=1127,[105]=1127,[106]=1127,[107]=1127,[108]=1127,[110]=1127, -- Kanto Gym Leaders (SEQ_GS_VS_GYMREADER_KANTO)
}
-- battle_controller_player.c victory BGM switch (SEQ_GS_WIN3 = 1131 vs SEQ_GS_WIN1 = 1128).
local leaderVictory = {
  [66]=true,[67]=true,[70]=true,[72]=true,[73]=true,[74]=true,[75]=true,[76]=true,
  [86]=true,[87]=true,[88]=true,[89]=true,[98]=true,[103]=true,[104]=true,[105]=true,
  [106]=true,[107]=true,[108]=true,[110]=true,[112]=true,
}

-- Battle_IsLeagueTrainerClass: Gym Leaders, the Elite Four and the Champion.
-- These are the classes with their own victory music.
function Trainer.league(class) return leaderVictory[class]==true end

function Trainer.baseMoney(cart,id,class)
  local own=cart.words and cart.words.baseMoney
  return own and own[id] or prize[class] or 4
end

function Trainer.class(cart,id) return Binary.reader(cart:member("a/0/5/5",id)).u8(1) end

function Trainer.isDouble(cart,id)
  if not cart or not id or id<=0 then return false end
  local info=Binary.reader(cart:member("a/0/5/5",id))
  return info.size>=20 and info.u32(16)==2
end

function Trainer.battleMusic(class)
  return battleThemes[class] or 1117
end

function Trainer.victoryMusic(class)
  return leaderVictory[class] and 1131 or 1128
end

function Trainer.text(cart,id,kind)
  local offset = Binary.reader(cart:member("a/1/3/1",0)).u16(id*2)
  local entries = Binary.reader(cart:member("a/0/5/7",0))
  while offset+4<=entries.size and entries.u16(offset)==id do
    if entries.u16(offset+2)==kind then return Rules.message(cart,728,offset/4) end
    offset=offset+4
  end
end

-- CreateNPCTrainerParty: the personality of a trainer's Pokémon is always the
-- same. LCRandom starts from what the data says about it and is asked once for
-- every number of the class. choice picks the gender and the ability.
local function personality(sum,class,choice)
  local roll,seed=sum,sum
  for _=1,class do
    local low=seed%65536
    seed=(((seed-low)/65536*0x4E6D+low*0x41C6)%65536*65536+low*0x4E6D+0x6073)%4294967296
    roll=math.floor(seed/65536)
  end
  return (roll*256+choice)%4294967296
end

function Trainer.load(cart,p,id)
  local info = Binary.reader(cart:member("a/0/5/5",id))
  local data = Binary.reader(cart:member("a/0/5/6",id))
  local flags,class,count=info.u8(0),info.u8(1),info.u8(3)
  assert(count>0 and count<=6 and flags<=3,"Invalid "..(cart.label or "Johto").." trainer")
  local double=info.size>=20 and info.u32(16)==2
  local items={}
  for off=4,10,2 do
    if off+2<=info.size then
      local item=info.u16(off)
      if item>0 then items[#items+1]=item end
    end
  end
  local name=class==23 and (p.rivalName or "???") or Rules.message(cart,729,id)
  local trainer={
    id=id,class=class,name=name,title=Rules.message(cart,730,class),party={},
    double=double,items=items,
    battleMusic=Trainer.battleMusic(class),victoryMusic=Trainer.victoryMusic(class),
  }
  -- This number picks both gender and ability slot, and an override also
  -- carries over to the party members after it.
  local selector=women[class] and 0x78 or 0x88
  -- TRPOKE has a six-byte header, optional held item / four moves,
  -- and a trailing capsule. Species and form share the same halfword.
  local pos=0
  for i=1,count do
    local level,species=data.u16(pos+2),data.u16(pos+4)%1024
    local form,difficulty=math.floor(data.u16(pos+4)/1024),data.u8(pos)
    local iv=math.floor(difficulty*31/255)
    local override=data.u8(pos+1)
    local ratio=Binary.reader(cart:member("a/0/0/2",species)).u8(16)
    local gender,slot=override%16,math.floor(override/16)
    if gender~=0 then selector=(ratio+(gender==1 and 2 or -2))%4294967296 end
    if slot==1 then selector=selector-selector%2
    elseif slot==2 then selector=selector-selector%2+1 end
    pos=pos+6
    local item,ids
    if flags>=2 then item=data.u16(pos); pos=pos+2 end
    if flags%2==1 then
      ids={}
      for j=0,3 do
        local move=data.u16(pos+2*j)
        if move~=0 then ids[#ids+1]=move end
      end
      pos=pos+8
    end
    local capsule=data.u16(pos)
    pos=pos+2
    local mon=Rules.mon(cart,species,level,nil,ids,iv,nil,form)
    local pid=personality(difficulty+level+species+id,class,selector)
    mon.seals=BallCapsules.trainer(cart,capsule)
    mon.pid,mon.iv,mon.form=pid,iv,form>0 and form or nil
    Stats.count(cart,mon,iv,nil,pid%25)
    if pid%2==1 and mon.secondAbility~=0 then mon.ability=mon.secondAbility end
    local monGender=ratio==255 and 2 or (ratio==254 or ratio~=0 and pid%256<ratio) and 1 or 0
    mon.friendship=255
    for _,move in ipairs(mon.moves) do if move.id==218 then mon.friendship=0 end end -- Frustration
    mon.item,mon.gender,mon.female=item,monGender,monGender==1
    mon.shiny=false -- OT_ID_RANDOM_NO_SHINY
    Rules.hold(cart,mon,item)
    trainer.party[i]=mon
  end
  trainer.party=DSHooks.trainerParty(DSHooks.owner(p),class,id,trainer.party)
  trainer.prize=trainer.party[#trainer.party].level*4*(double and 2 or 1)*Trainer.baseMoney(cart,id,class)
  return trainer
end

-- Trainer graphics use 80x80 OBJ cells. Each pose has a 64x64
-- square, two right and bottom strips, and a 16x16 corner.
local parts = {{0,0,8,8,0},{64,0,2,4,64},{64,32,2,4,72},{0,64,4,2,80},{32,64,4,2,88},{64,64,2,2,96}}
local function drawPose(cart,trainer,path,pose,x,y)
  trainer.frames=trainer.frames or {}
  if not trainer.frames[pose] then
    local images,base={},(trainer.backID or trainer.class)*5
    for i,p in ipairs(parts) do
      images[i]=Art.tiles(cart,path,base,base+1,p[3],p[4],{first=100*(pose-1)+p[5]})
    end
    trainer.frames[pose]=images
  end
  for i,part in ipairs(parts) do
    love.graphics.draw(trainer.frames[pose][i],x+part[1],y+part[2])
  end
end

-- The Castle Valet stands beside Lady Caitlin, who has colors of her own, so
-- their picture is cut up in another way.
local valet = 102
function Trainer.draw(cart,trainer,x,y,time)
  local path="a/0/5/8"
  if trainer.class==valet then
    trainer.pair=trainer.pair or Art.cell(cart,path,valet*5,valet*5+2,0,valet*5+1,nil,2)
    return trainer.pair(x+40,y+40)
  end
  if not trainer.count then trainer.count=math.floor((#cart:member(path,trainer.class*5)-48)/3200) end
  local pose=trainer.count==3 and time<0.7 and ({1,2,3,2})[math.floor(time*6)%4+1] or 1
  drawPose(cart,trainer,path,pose,x,y)
end

function Trainer.back(cart,trainer,time,slide,following)
  -- TrainerClassToBackpicID picks the pointing pose banks for an
  -- on-foot follower. The other banks show the Poké Ball throw.
  local path="a/0/0/6"
  local id=trainer.class+(following and 15 or 0)
  if trainer.backID~=id then
    trainer.backID=id
    trainer.frames=nil
    trainer.cells=Cells.parse(Art.member(cart,path,id*5+2)).cells
    trainer.sequence=assert(Animation.nanr(Art.member(cart,path,id*5+3)))
  end
  local ticks=math.floor(time*30+1e-6)
  local frame=Animation.frame(trainer.sequence,trainer.throw and 1 or 0,ticks*2)
  local pose=frame.cell_id+1
  local topLeft=trainer.cells[pose].oams[1]
  -- gBattlerPokepicPositions stores the center, (64,112) when stationary.
  -- The NCER translates all six pieces as the trainer leans forward.
  local x=64+(slide or 0)-5*ticks+topLeft.x
  drawPose(cart,trainer,path,pose,x,112+topLeft.y)
end

return Trainer
