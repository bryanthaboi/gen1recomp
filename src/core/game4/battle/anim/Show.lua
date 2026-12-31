-- Starts the pictures of a move for the battle on screen. The whole script
-- runs at once, with random numbers of its own, and Draw.lua shows what it
-- noted down for each tick. Nothing here changes the battle.
local MoveList = require("src.core.game4.MoveList")
local Portrait=require("src.core.game4.battle.Portrait")
local Forms=require("src.core.game4.Forms")
local Rules=require("src.core.game4.battle.Rules")
local Shiny=require("src.core.game4.battle.Shiny")
local System=require("src.core.game4.battle.anim.System")
local Sounds=require("src.core.game4.battle.anim.Sounds")
require("src.core.game4.battle.anim.Effects")
local Show={}
local weathers={rain=1,sand=2,sun=3,hail=4}

-- gBattlerPokepicPositions: singles 0 and 1, doubles ours 2 and 4, theirs 3 and 5.
local places={[0]={64,112},{192,50},{44,112},{212,50},{84,120},{172,42}}

-- Messages whose pictures are not a move's. After a move, on whoever it is
-- about: sleep, poison, a burn and so on (the sub-scripts of battle_command.c).
Show.after={[47]=1,[50]=1,[63]=2,[66]=2,[79]=2,[85]=3,[88]=3,[101]=4,[120]=5,[123]=5,[156]=6,
  [449]=12,[750]=12,[753]=12,[762]=13,[765]=13,[622]=12,[662]=13,[1168]=2,[1171]=3}
-- By themselves: why a Pokémon can't move, and the end of a turn.
Show.alone={[299]=1,[73]=2,[95]=3,[111]=4,[130]=5,[150]=6,[165]=7,[533]=14,[1030]=14,[424]=30,[414]=31,
  [296]=32,[262]=33,[539]=40,[801]=19,[805]=21,[808]=22,[811]=20,[813]=18}
for _,id in ipairs({622,662,1168,1171}) do Show.alone[id]=Show.after[id] end
-- Held items that heal, cure or hurt.
for _,id in ipairs({597,692,756,759,875,878,881,884,887,890,893,896,899,902,905,908,1132,1157,1254}) do
  Show.alone[id],Show.after[id]=10,10
end
for _,id in ipairs({912,1131,1150,1160,1251}) do Show.after[id]=10 end
Show.alone[912]=10 -- after hurting itself in confusion
-- The weather comes before its message when the battle begins and when an
-- ability brings it. During a move the picture is the move's own.
Show.ahead={[619]=19,[695]=21,[698]=22,[701]=20,[799]=19,[804]=21,[807]=22,[810]=20,[813]=18}
Show.wraps={[20]=33,[35]=34,[83]=35,[463]=36,[128]=37,[250]=38,[328]=39}
-- Nothing came of the move, which then shows no pictures. The second list is
-- for moves that only do this. An attack would have been seen first.
local nothing={[12]=true,[18]=true,[622]=true,[21]=true,[24]=true,[27]=true,[628]=true,[635]=true,[638]=true,[656]=true,[714]=true,[796]=true,[1235]=true}
local refused={[57]=true,[76]=true,[98]=true,[133]=true,[159]=true,[187]=true,[198]=true,[200]=true,[323]=true,
  [326]=true,[329]=true,[351]=true,[607]=true,[644]=true,[647]=true,[650]=true,[653]=true,[659]=true,[686]=true,
  [689]=true,[692]=true,[704]=true,[727]=true,[734]=true,[768]=true,[771]=true,[795]=true,[798]=true,[819]=true}
function Show.fails(move,outcome)
  return nothing[outcome] or move.category==2 and refused[outcome] or false
end

-- The Pokémon by battler number: even ones are ours. One that has fallen is
-- gone, except when this very move brought it down. dolls says who stands
-- behind a substitute, where that isn't what the battle says by now.
local function battlers(b,user,target,dolls)
  local list,held={},b.held or {}
  local function add(number,type,mon)
    if mon and (mon.hp>0 or mon==user or mon==target) then
      local body=held[mon] and held[mon].body or mon
      list[number]={type=type,mon=mon,species=body.species,look=Portrait.of(body),female=body.female}
    end
  end
  if b.double then
    add(0,2,b.allies[1]) add(2,4,b.allies[2]) add(1,3,b.foes[1]) add(3,5,b.foes[2])
  else add(0,0,b.ally) add(1,1,b.foe) end
  for number,at in pairs(list) do
    local mon,back=at.mon,at.type%2==0
    at.back=back
    at.x=at.type==0 and b.allyX or places[at.type][1]
    at.base=places[at.type][2]
    at.height=Portrait.lift(b.cart,at.look,back,at.female)
    at.y=at.base+at.height
    at.info=Portrait.timing(b.cart,at.species,false)
    at.shadowHeight=back and 0 or at.info.shadowHeight
    -- Out of sight as the action began, and still out of reach (Fly, Dig).
    local volatile=mon.volatile or {}
    at.vanished,at.away=volatile.unseen~=nil,volatile.rolling and volatile.rolling.away~=nil
    local doll=dolls and dolls[mon]
    if doll==nil then doll=mon.volatile and mon.volatile.substitute end
    if doll then
      at.image={battler=number,mode=2,target=number}
      at.height=Portrait.dollLift(b.cart,back)
      at.y,at.shadowHeight=at.base+at.height,0
    end
  end
  return list
end

-- Which picture a battler shows after a script changed it: 0 is the target's
-- seen from the user's side, 2 the Substitute doll, 3 its own other side.
function Show.picture(show,pic,index)
  local cart=show.cart
  if type(pic)~="table" then
    local at=show.battlers[pic]
    return Portrait.get(cart,at.look,at.back,index,at.female,Shiny.of(show.player,at.mon),"battle_anim",at.mon)
  end
  local at=show.battlers[pic.battler]
  if pic.mode==2 then return Portrait.doll(cart,at.back) end
  local who=pic.mode==0 and show.battlers[pic.target] or at
  return Portrait.get(cart,who.look,at.back~=(pic.mode==3),index,who.female,Shiny.of(show.player,who.mon),"battle_anim",who.mon)
end

-- Turns of a move that look different. Damage tells a strike from the turn
-- spent charging. Others need battle.look.
local strikes={[13]=true,[19]=true,[76]=true,[91]=true,[117]=true,[130]=true,[143]=true,[248]=true,
  [264]=true,[291]=true,[340]=true,[467]=true}
local function variant(b,user,target,move,dealt)
  local id=move and move.id and MoveList.base(move.id)
  if strikes[id] then return dealt>0 and 1 or 0 end
  if id==217 then return dealt==0 and target.hp>0 and 1 or 0 end -- Present heals
  if id==174 then return (user.primary==7 or user.secondary==7) and 1 or 0 end -- Curse of a Ghost
  return 0
end

-- Secret Power borrows the pictures of a move that suits the ground.
local ground=0x18E44
local function pictures(b,id)
  if MoveList.base(id)==290 then
    local field=b.ui and b.ui.field
    local terrain=field and field.row.terrain or b.terrain or 0
    local ok,list=pcall(function() return b.cart:tableAt(7,ground,0x64) end)
    if ok then
      local r=require("src.import.gen5.Binary").reader(list)
      id=terrain<24 and r.u32(4*terrain) or 161
    end
  end
  return MoveList.known(id) and id or 1
end

-- effect: the number of a script that belongs to no move. dealt: HP lost.
-- battle.look can say what only the rules know: variant and power, and
-- about, whom the outcome is about. It lasts for one Animation.action.
function Show.new(b,user,target,move,dealt,effect,dolls)
  if not (b.cart and b.cart.archive and b.cart.tableAt) then return end
  target=target or user
  local list=battlers(b,user,target,dolls)
  local attacker,defender
  for number,at in pairs(list) do
    if at.mon==user then attacker=number end
    if at.mon==target then defender=number end
  end
  if not attacker or not defender then return end
  local look=b.look or {}
  local cart=b.cart
  local show={cart=cart,player=b.player,battlers=list}
  local record=b.recordAt and b:isAlly(user) and b:recordAt(b:position(user))
  local ok,result=pcall(System.run,cart,effect and "a/0/6/1" or "a/0/1/0",effect or pictures(b,move.id or 165),{
    battlers=list,attacker=attacker,defender=defender,double=b.double,
    variant=look.variant or variant(b,user,target,move,dealt or 0),
    weather=weathers[Rules.weather(b.weather,user,target) or ""] or 0,
    power=look.power or move and move.power,damage=dealt,friendship=record and record.friendship,
    follower=attacker==0 and b.followerSlot~=nil and b.followerSlot==b.active,
    length=function(id) return Sounds.length(cart,id) end,
    cryLength=function(pattern) return Sounds.cry(cart,Forms.voice(user),pattern) end,
    swap=function(number,mode,other)
      local at=list[number]
      if mode==2 then return {y=at.base+Portrait.dollLift(cart,at.back),shadowHeight=0} end
      local who,back=mode==0 and list[other] or at,at.back~=(mode==3)
      return {y=at.base+Portrait.lift(cart,who.look,back,who.female),
        shadowHeight=back and 0 or Portrait.timing(cart,who.species,false).shadowHeight}
    end})
  if not ok then
    print((cart.label or "Johto").." move pictures unavailable: "..tostring(result))
    return
  end
  show.record,show.length,show.hit,show.sounds,show.user=result,result.length,result.hit,result.sounds,user
  -- The record of a move says whether the HP boxes stay and the shadows go.
  if not effect then
    local flags=move.flags or 0
    show.hideBoxes=flags%128<64
    show.hideShadows=flags>=128
  else
    show.hideBoxes=effect>=18 and effect<=22 or effect>=31 and effect<=39 and effect~=33
    show.hideShadows=effect==36 or effect==38
  end
  return show
end

-- What to draw at a frame of the timeline, if anything.
function Show.frame(show,frame)
  local tick=math.floor(frame-show.at+1e-6)+1
  return tick>=1 and show.record[tick] or nil
end
return Show
