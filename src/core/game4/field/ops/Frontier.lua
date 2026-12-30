-- The Battle Frontier: 258, 408 to 419, 443, 444, 520, 521, 555 to 557, 627,
-- 628, 631 to 640, 643 to 647, 649 to 655, 657, 680, 682, 692 to 694, 702
-- and 846. No script uses 648.
-- Reference: pokeheartgold's scrcmd_9.c, scrcmd_c.c, scrcmd_battle_hall.c,
-- scrcmd_battle_castle.c, scrcmd_battle_arcade.c and scrcmd_move_tutor.c.
-- A place's own module (P/frontier/Factory.lua and so on) can bring more in
-- its table ops, as here.
local App = require("src.core.game4.frontier.App")
local Binary = require("src.import.gen5.Binary")
local Board = require("src.core.game4.frontier.Board")
local Records = require("src.core.game4.Records")
local Save = require("src.core.game4.frontier.Save")
local ScratchCard = require("src.core.game4.frontier.ScratchCard")
local Select = require("src.core.game4.frontier.Select")
local Tower = require("src.core.game4.frontier.Tower")
local Trainers = require("src.core.game4.frontier.Trainers")
local Tutors = require("src.core.game4.frontier.Tutors")
local Wifi = require("src.core.game4.frontier.Wifi")
local WifiClub = require("src.core.game4.field.WifiClub")
local WifiDesk = require("src.core.game4.frontier.WifiDesk")
local pause = coroutine.yield

-- Something in front of the field: open gets what to call when it is over.
-- The script goes on once it is gone.
local function screen(s,open)
  local over,answer
  s:flush()
  open(function(result) over,answer = true,result end)
  repeat pause("wait",0) until over
  return answer
end

-- FrontierFieldSystem_SetReturnWarp: an elevator down from here comes out
-- where the player stands, and so does Continue (App:save).
local function home(s)
  local p = s.p
  p.dynamicWarp = {map=p.map,warp=0,x=p.x,z=p.z,dir="up"}
  s:flag(0x966,true)
end

local function number(value) return value==true and 1 or value or 0 end

-- What the desk asks of the challenge. It gets the argument, the script and
-- what the variable for the answer held.
local desk = {
  [1]=function(tower,count,s) return Tower.partyFits(s.cart,s.p,count==0 and tower.count or count) end,
  [2]=function(_,_,s) App.restart({game=s.game}) end,
  [3]=function(_,_,s) Save.drop(s.p) end,
  [4]=function(_,_,s) return Tower.waiting(s.cart,s.p)~=nil end,
  [5]=function(_,_,s) home(s) end,
  [6]=function(_,_,s) s:flag(0x966,nil) end,
  [8]=function(_,mode,s) return Save.stat(s.p,mode*2+1) end,
  [9]=function(_,_,s) return Wifi.lost(s.p) end,
  [10]=function(_,_,s) return Wifi.rank(s.p) end,
  [11]=function(_,on,s) Save.setFlag(s.p,5,on~=0) end,
  [12]=function(_,_,s) return Save.flag(s.p,5) end,
  [14]=function(_,_,s) return Tower.forfeit(s.p) end,
  [15]=function(_,_,s) return Wifi.of(s.p).room~=nil end,
  [16]=function(_,kind,s,connected)
    if connected~=WifiClub.connected then return 1 end
    return screen(s,function(done) WifiDesk.open(s.game,kind,done) end)
  end,
  [30]=function(tower,_,s)
    tower.chosen = screen(s,function(done) Select.open(s.game,"tower",tower.count,done) end)
  end,
  [31]=function(tower)
    if not tower.chosen then return 0 end
    tower:choose(tower.chosen)
    return 1
  end,
  [32]=function(tower) return tower:doubles() end,
  [35]=function(tower) return tower:finished() end,
  [37]=function(tower) tower:record(false) end,
  [38]=function(tower) tower:record(true) end,
  [39]=function(tower) tower:keep() end,
  [41]=function(tower,which)
    return Trainers.sprite(tower.cart,tower:class(which))
  end,
  [43]=function(tower) return tower.mode end,
  [45]=function(tower) return tower.palmer end,
  [47]=function() end,
  [48]=function(tower) return tower:palmerRibbon() end,
  [49]=function(tower) return tower:otherRibbon() end,
  [50]=function(tower,which) tower.ally = which end,
  [51]=function(tower) return tower.ally end,
  [52]=function(tower) tower:draw() end,
  [53]=function(tower,which) return tower.slots[which+1] end,
  [54]=function(tower,_,s)
    local up,ribbon = Wifi.won(s.p)
    tower.ribbon = ribbon or tower.ribbon
    return up
  end,
  [55]=function(tower,which) return tower:sprite(which) end,
  [56]=function(tower) tower:invite() end,
  [57]=function(tower) return tower:shuffle() end,
  [58]=function() end,
  [100]=function(tower) return tower==nil end,
}

-- Frontier_NewBannedSpeciesMessageFormat: only the ones the player has seen
-- are named, and there is a message for every number of them.
local function banned(s,first,count)
  local list,names = Binary.reader(s.cart:table("frontier.banned")),{tostring(s:get(count))}
  for at=0,list.size-2,2 do
    local id = list.u16(at)
    if s.p.seen[tostring(id)] then names[#names+1] = s.game.dialogue:message(237,id) end
  end
  s:message(s.bank,first+#names-1,names)
  s:flush()
end

-- ------- the desks of the Hall, the Castle and the Arcade

local HALL,OTHER = "hall","other"
-- BattleHall_DoesPartyContainEligibleMons
local function hallFits(s,count)
  local list,same = {},false
  for _,mon in ipairs(s.p.party) do
    if not mon.egg and mon.level>=30 and not Trainers.banned(s.cart,mon.species,mon.form or 0) then
      list[#list+1] = mon.species
      for i=1,#list-1 do same = same or list[i]==mon.species end
    end
  end
  if count==2 then return same end
  return #list>=count
end

-- What a desk asks for: 0 whether the party has a team, 1 whether a streak
-- goes on, 2 the Hall's species, 3 to end the streak, 4 to choose a team.
local function action(place)
  local kind = place=="hall" and HALL or OTHER
  return function(s,what,value,var)
    local type = s:get(value)
    if what==0 then
      s:set(var,kind==HALL and hallFits(s,type) or kind==OTHER and Tower.partyFits(s.cart,s.p,type,true))
    elseif what==1 then s:set(var,Save.going(s.p,place,type))
    elseif what==2 then s:set(var,Save.stat(s.p,36+type*12))
    elseif what==3 then Save.stop(s.p,place,type)
    elseif what==4 then
      local count = kind==HALL and (type==1 and 2 or 1) or type>=2 and 2 or 3
      s.game.entered = {slots=screen(s,function(done) Select.open(s.game,kind,count,done) end)}
    end
  end
end
local function entered(s,...)
  local slots = s.game.entered and s.game.entered.slots
  s.game.entered = nil
  for i,var in ipairs({...}) do
    if slots then s:set(var,slots[i] or 0) elseif i==1 then s:set(var,255) end
  end
end
local function stop(place) return function(s,type) Save.stop(s.p,place,s:get(type)) end end

-- ------- the Hall's records of each species, for the woman who counts them

local function total(s,every)
  local sum,used = 0,0
  for species=0,493 do
    local one = Save.species(s.p,0,species)
    sum = sum+one
    if one+Save.species(s.p,1,species)+Save.species(s.p,2,species)>0 then used = used+1 end
  end
  return every and used or sum
end
-- battleHallWinStreakBP: a sum of the records and the points for it.
local function goals(cart)
  local r,list = Binary.reader(cart:table("hall.streakPoints")),{}
  for i=1,r.size/8 do list[i] = {r.u32(i*8-8),r.u32(i*8-4)} end
  return list
end

local Frontier = {screen=screen,ops={
  [258]={"LinkSyncClearPackets","",run=function() end}, -- nobody has sent any
  [408]={"OpenBattleRoomResults","hh",run=function(s,leaders)
    leaders = s:get(leaders)==1
    screen(s,function(done) Board[leaders and "leaders" or "results"](s.game,done) end)
  end},
  [409]={"FrontierAssertCleared","",run=function() end},
  [410]={"FrontierFieldSystemInit","hh",run=function(s,resume,mode)
    s.game.frontier = Tower.new(s.game,s:get(resume)~=0,s:get(mode))
  end},
  [411]={"FrontierFieldSystemFree","",run=function(s) s.game.frontier = nil end},
  [412]={"BattleTowerAction","hhh",run=function(s,action,value,var)
    local result = assert(desk[action],"unknown action of the Battle Tower")(s.game.frontier,s:get(value),s,s:get(var))
    if result~=nil then s:set(var,number(result)) end
  end},
  [413]={"BattleTowerGetAllyMonSpeciesAndMove","hhhh",run=function(s,ally,which,species,move)
    local mon = s.game.frontier.allies[s:get(ally)].mons[s:get(which)+1]
    s:set(species,mon.species)
    s:set(move,mon.moves[1])
  end},
  [414]={"BattleTowerClaimRecordMilestone","h",run=function(s,var) s:set(var,Tower.trophy(s.p,true)) end},
  [415]={"BattleTowerGetRecordMilestone","h",run=function(s,var) s:set(var,Tower.trophy(s.p)) end},
  -- Two systems: no script gets as far as 416 and 417 alone.
  [416]={"BattleTowerSendLinkData","hhh",run=function(s,_,_,var) s:set(var,1) end},
  [417]={"BattleTowerCheckLinkPartner","hh",run=function(s,_,var) s:set(var,0) end},
  [418]={"GetBattleRoomLeadersRoom","hh",run=function(s,rank,room)
    local list = Wifi.of(s.p).leaders or {rank=0,room=0}
    s:set(rank,list.rank)
    s:set(room,list.room)
  end},
  [419]={"BattleRoomHasLeaders","h",run=function(s,var)
    local list = Wifi.of(s.p).leaders
    s:set(var,list~=nil and #list.list>0)
  end},
  [443]={"MsgBoxFrontierOpponentIntro","b",run=function(s,which)
    local tower = s.game.frontier
    if not tower then return end
    s:flush()
    s.pending = tower:says(which)
    s:flush()
  end},
  [444]={"MsgBoxFrontierBannedSpecies","bhhb",run=banned},
  [520]={"SetFlagUnk975","",run=function(s) s:flag(0x975,true) end},
  [521]={"ClearFlagUnk975","",run=function(s) s:flag(0x975,nil) end},
  [555]={"GiveBattlePoints","h",run=function(s,points)
    Records.add(s.p,69,s:get(points))
    Save.give(s.p,s:get(points))
  end},
  [556]={"TakeBattlePoints","h",run=function(s,points)
    Records.add(s.p,70,s:get(points))
    Save.take(s.p,s:get(points))
  end},
  [557]={"CheckBattlePoints","hh",run=function(s,points,var)
    s:set(var,Save.points(s.p)>=s:get(points))
  end},
  [627]={"LaunchFrontier","b",run=function(s,room)
    screen(s,function(done)
      App.open(s.game,room,(room==5 or room==6) and s.game.frontier or nil,done)
    end)
  end},
  [631]={"OpenFrontierRecords","hhh",run=function(s,mode,place,species)
    screen(s,function(done) Board.open(s.game,s:get(mode),s:get(place),s:get(species),done) end)
  end},
  [628]={"BattleFactoryResetStreak","hh",run=function(s,type,level)
    Save.stop(s.p,"factory",s:get(level)*4+s:get(type))
  end},
  [633]={"BattleHallAction","hhh",run=action("hall")},
  [634]={"BattleHallCheckSpecies","hh",run=function(s,_,var) s:set(var,1) end},
  [635]={"BattleHallGetPartySelection","hh",run=entered},
  [636]={"BattleHallResetStreak","h",run=stop("hall")},
  [637]={"BattleCastleAction","hhh",run=action("castle")},
  [638]={"BattleCastleCheckTeam","hhh",run=function(s,_,_,var) s:set(var,0) end},
  [639]={"BattleCastleGetPartySelection","hhh",run=entered},
  [640]={"BattleCastleResetStreak","h",run=stop("castle")},
  [643]={"BattleArcadeAction","hhh",run=action("arcade")},
  [644]={"BattleArcadeCheckTeam","hhh",run=function(s,_,_,var) s:set(var,0) end},
  [645]={"BattleArcadeGetPartySelection","hhh",run=entered},
  [646]={"BattleArcadeResetStreak","h",run=stop("arcade")},
  [632]={"CountPartyMonsOfSpecies","hh",run=function(s,var,species)
    species = s:get(species)
    local count,seen = 0,{}
    for _,mon in ipairs(s.p.party) do
      if not mon.egg then
        if species==0 and seen[mon.species] then count = 1 break end
        if species==mon.species then count = count+1 end
        seen[mon.species] = true
      end
    end
    s:set(var,count)
  end},
  [647]={"GetPartySlotWithSpecies","hh",run=function(s,var,species)
    s:set(var,255)
    for i,mon in ipairs(s.p.party) do
      if not mon.egg and mon.species==s:get(species) then s:set(var,i-1) break end
    end
  end},
  [649]={"ScratchOffCard","",run=function(s)
    s.game.scratched = screen(s,function(done) ScratchCard.open(s.game,done) end)
  end},
  [650]={"ScratchOffCardEnd","",run=function(s) s.game.scratched = nil end},
  [651]={"GetScratchOffPrize","hhh",run=function(s,card,item,kind)
    local prize = s.game.scratched and s.game.scratched[s:get(card)+1] or {item=0,kind=0}
    s:set(item,prize.item)
    s:set(kind,prize.kind)
  end},
  [652]={"GetTutorMoveListPageCount","hhh",run=function(s,slot,tutor,var)
    s:set(var,Tutors.pages(s.cart,s.p.party[s:get(slot)+1],s:get(tutor)))
  end},
  [653]={"MoveTutorChooseMove","hhhh",run=function(s,slot,tutor,page,var)
    s:flush()
    local items = {}
    for _,row in ipairs(Tutors.page(s.cart,s.p.party[s:get(slot)+1],s:get(tutor),s:get(page))) do
      local slots = row.move and {s.game.dialogue:message(750,row.move),("%2d"):format(row.cost)} or s.buffers
      if row.move then s.buffers[1],s.buffers[2] = slots[1],slots[2] end
      items[#items+1] = {text=s.game.dialogue:message(s.bank,row.message,slots),value=row.move or row.value}
    end
    s:set(var,pause("list",items))
  end},
  [654]={"TutorMoveTeachInSlot","hhh",run=function(s,slot,at,move)
    Tutors.teach(s.cart,s.p.party[s:get(slot)+1],s:get(at)+1,s:get(move))
  end},
  [655]={"TutorMoveGetPrice","hh",run=function(s,move,var) s:set(var,Tutors.price(s.cart,s:get(move))) end},
  -- What the judge says about the stat with the best start. Of several he
  -- names another one every time.
  [657]={"StatJudge","hhhh",run=function(s,slot,sum,best,value)
    local record = s.p.party[s:get(slot)+1]
    local ivs = require("src.core.game4.battle.Roster").mon(s.cart,record).ivs
    if not ivs then -- a Pokémon of an older save has one number for all
      ivs = {}
      for i=1,6 do ivs[i] = record.iv or 15 end
    end
    local list,all,high = {ivs[1],ivs[2],ivs[3],ivs[4],ivs[5],ivs[6]},0,0
    for i=1,6 do all,high = all+list[i],math.max(high,list[i]) end
    local at = s.game.judged or 0
    while list[at+1]~=high do at = (at+1)%6 end
    s.game.judged = (at+1)%6
    s:set(sum,all)
    s:set(best,({[0]=122,123,124,127,125,126})[at])
    s:set(value,high)
  end},
  [680]={"AddSpecialGameStat2","h",run=function(s,event) Records.score(s.p,event) end},
  [682]={"CheckFieldHeapFreeSize","h",run=function() end},
  [692]={"BufferBattleHallStreak","bbbbhh",run=function(s,one,two,three,four,level,result)
    local sum,points,reached,goals = total(s),0,1,goals(s.cart)
    local before = s:get(level)
    local at = before
    for i=before+1,#goals do
      if goals[i][1]<=sum then points,at,reached = points+goals[i][2],at+1,i end
    end
    s:set(level,at)
    s.buffers[one+1] = tostring(sum)
    Records.add(s.p,69,points)
    Save.give(s.p,points)
    s:set(result,sum==0 and 0 or before>=#goals and 3 or at~=before and 1 or 2)
    if sum>0 and before>=#goals then return end
    s.buffers[two+1] = tostring(goals[reached][1])
    s.buffers[three+1] = tostring((goals[at+1] or goals[#goals])[1])
    s.buffers[four+1] = tostring(points)
  end},
  [693]={"BattleHallCountUsedSpecies","h",run=function(s,var) s:set(var,total(s,true)) end},
  [694]={"BattleHallGetTotalStreak","h",run=function(s,var) s:set(var,math.min(10000,total(s))) end},
  [846]={"BufferSpeciesNameIndef","bhhb",run=function(s,slot,species)
    s.buffers[slot+1] = s.game.dialogue:message(238,s:get(species),nil,{plain=true,inks="raw"})
  end},
  [702]={"BattleTowerSetUpMultiBattle","",run=function() end}, -- notes where a friend lives
}}

for _,place in ipairs({"Factory","Hall","Castle","Arcade"}) do
  for id,op in pairs(require("src.core.game4.frontier."..place).ops or {}) do Frontier.ops[id] = op end
end

return Frontier
