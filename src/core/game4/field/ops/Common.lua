-- Commands that many places use, in the order of their numbers.
local bit=require("bit")
local Binary=require("src.import.gen5.Binary")
local Boxes=require("src.core.game4.field.Boxes")
local Choices=require("src.core.game4.field.Choices")
local Companion=require("src.core.game4.field.Companion")
local Door=require("src.core.game4.field.Door")
local DSHooks=require("src.mods.DSHooks")
local Forms=require("src.core.game4.Forms")
local Groups=require("src.core.game4.field.Groups")
local Identity=require("src.core.game4.Identity")
local Memo=require("src.core.game4.summary.Memo")
local Model=require("src.core.game4.title.Model")
local Primo=require("src.core.game4.field.Primo")
local Props=require("src.core.game4.Props")
local Records=require("src.core.game4.Records")
local Roster=require("src.core.game4.battle.Roster")
local Seen=require("src.core.game4.dex.Seen")
local dirs={[0]="up","down","left","right"}
local index={up=0,down=1,left=2,right=3}
local function nothing() end

-- The same menus as 749 to 752, without a line of help for each choice.
local function menu(s,bank,var) s.options,s.destination,s.menuBank={},var,bank end
local function choice(s,message,value)
  s.options[#s.options+1]={text=s.game.dialogue:message(s.menuBank,s:get(message),s.buffers),value=value}
end

local function face(s,id,dir)
  local o=s:actor(s:get(id))
  if o then o.dir=dirs[s:get(dir)] or o.dir end
end

-- GiveMon. It goes to the party or nowhere: the scripts look for room first.
local function giveMon(s,species,level,item,form,ability,to)
  local p=s.p
  if #p.party>=6 then return s:set(to,0) end
  species,item,form,ability=s:get(species),s:get(item),s:get(form),s:get(ability)
  local given=DSHooks.gift(s.game,{species=species,level=s:get(level)})
  if given.species~=species then species,form,ability=given.species,0,0 end
  local mon=Identity.new(s.cart,species)
  mon.species,mon.level,mon.ball,mon.nickname=species,given.level,4,given.nickname
  mon.item=item>0 and item or nil
  mon.form=form>0 and form or nil
  mon.ability=ability>0 and ability or nil
  Memo.met(p,mon)
  mon.metTerrain=24 -- src/scrcmd_party.c:32
  p.party[#p.party+1]=mon
  Roster.prepare(s.cart,p)
  Seen.catch(p,mon)
  s:set(to,1)
end

local function owns(s,species,eggs)
  for _,mon in ipairs(s.p.party) do
    if mon.species==species and (eggs or not mon.egg) then return true end
  end
  return false
end

-- Pokedex_CountJohtoDexOwned and its like: those that are only given away
-- don't count, and aren't needed.
local mythical={johto={[151]=true,[251]=true},
  national={[151]=true,[251]=true,[385]=true,[386]=true,[489]=true,[490]=true,[491]=true,[492]=true,[493]=true}}
local function complete(s,johto)
  local numbers=johto and Binary.reader(s.cart:member("a/1/3/8",0))
  local skip,count=mythical[johto and "johto" or "national"],0
  for species=1,493 do
    if s.p.caught[tostring(species)] and not skip[species] and (not johto or numbers.u16(2*species)~=0) then
      count=count+1
    end
  end
  return count>=(johto and 254 or 484)
end

-- SetTalkedTrainerMovement: a trainer who was spoken to keeps looking that
-- way, and so does the other one of a pair.
local function keepLooking(s)
  local one=s.object
  if not one then return end
  local movement=14+(index[one.dir] or 1)
  if one.trainer then
    for _,o in ipairs(s.game.world:allObjects(s.p.map)) do
      if o~=one and o.trainer==one.trainer and o.script~=one.script then
        o.movement,o.dir=movement,one.dir
      end
    end
  end
  one.movement=movement
end

-- The picture on a PC, one of two models. Its animations play like a door's.
local function findPC(s,tag)
  local game,p=s.game,s.p
  local cell=game.world:cell(p.map,p.x,p.z)
  game.scriptDoor=nil
  if not cell then return end
  local outdoor=s.cart:member("a/0/4/2",cell.area):byte(7)~=0
  local land=Binary.reader(s.cart:member("a/0/6/5",cell.model))
  local first=20+land.u16(18)+land.u32(0)
  for offset=first,first+land.u32(4)-1,48 do
    local id=land.u32(offset)
    if id==33 or id==138 then
      local list=Binary.reader(s.cart:member(outdoor and "a/1/0/7" or "a/1/0/8",id))
      if list.u8(7)>=2 then
        game.scriptDoor=setmetatable({cart=s.cart,cell=cell,offset=offset,id=id,tag=tag,sounds={},
          open=Props.load(s.cart,list.u32(8)),close=Props.load(s.cart,list.u32(12)),
          -- Doors are outdoor models. This one may be of a room.
          sample=function(pc,set)
            pc.model=pc.model or Model.new(s.cart:member(outdoor and "a/0/4/0" or "a/1/4/8",id),set)
            return Door.sample(pc,set)
          end},Door)
      end
      return
    end
  end
end
local function power(on)
  return function(s,tag)
    local pc=s.game.scriptDoor
    if pc and pc.tag==tag then pc:play(s.game,on) end
  end
end

local function password(s,...)
  local words={}
  for i=1,4 do words[i]=s:get((select(i,...))) end
  return Primo.read(s.cart,s.p.trainerId,words)
end

-- sPokemonCenterMaps, and the building in front of the Pokémon League.
local centers={}
for _,map in ipairs({69,81,158,166,169,185,226,236,246,293,358,393,407,428,434,466,475,482,501,508,511,514,
    528,534}) do centers[map]=1 end
centers[300]=2

local function leaves(mon)
  if not mon then return 0 end
  local mask,count=mon.shinyLeaves or 0,0
  for i=0,4 do if bit.band(mask,2^i)~=0 then count=count+1 end end
  return count
end
local crown=32

return {ops={
  [35]={"CheckFlagVar","hh",run=function(s,flag,to) s:set(to,s.p.flags[tostring(s:get(flag))]==true) end},
  [64]={"MultichoiceInitStdGmm","bbbbh",run=function(s,_,_,_,_,var) menu(s,191,var) end},
  [65]={"MultichoiceInit","bbbbh",run=function(s,_,_,_,_,var) menu(s,s.bank,var) end},
  [66]={"MultichoiceItemAdd","bb",run=choice},
  [67]={"MultichoiceExec","",run=function(s)
    s:flush()
    s:set(s.destination,coroutine.yield("list",s.options))
  end},
  [746]={"TouchscreenMenuHide","",run=function(s) Choices.hide(s.game,true,s.pending~=nil) end},
  [747]={"TouchscreenMenuShow","",run=function(s) Choices.hide(s.game) end},
  [137]={"GiveMon","hhhhhh",run=giveMon},
  [197]={"BufferMoveName","bh",run=function(s,slot,move)
    s.buffers[slot+1]=s.game.dialogue:message(750,s:get(move))
  end},
  [239]={"MonGetGender","hh",run=function(s,slot,to)
    local mon=s.p.party[s:get(slot)+1]
    s:set(to,mon and Roster.mon(s.cart,mon).gender or 2)
  end},
  -- 338, 341 and 342 change the map's own list before anybody is in place.
  -- World forgets it on the way out, so the next visit starts from the
  -- cartridge again.
  [338]={"MovePerson","hhh",run=function(s,id,x,z)
    local o=s:actor(s:get(id))
    if o then o.x,o.z=s:get(x),s:get(z) end
  end},
  [341]={"SetObjectFacing","hh",run=face},
  [342]={"MoveWarp","hhh",run=function(s,id,x,z)
    s.game.world:allObjects(s.p.map)
    local warp=s.game.world.events[s.p.map].warps[s:get(id)+1]
    if warp then warp.x,warp.z,warp.moved=s:get(x),s:get(z),true end
  end},
  [344]={"SetObjectFacingAndUpdateDraw","hh",run=face},
  [380]={"Random","hh",run=function(s,to,count) s:set(to,math.random(0,math.max(1,s:get(count))-1)) end},
  [389]={"PlayerHasSpecies","hh",run=function(s,to,species) s:set(to,owns(s,s:get(species))) end},
  [420]={"IncGameStat","h",run=function(s,id) Records.add(s.p,id) end},
  [423]={"CheckJohtoDexComplete","h",run=function(s,to) s:set(to,complete(s,true)) end},
  [424]={"CheckNationalDexComplete","h",run=function(s,to) s:set(to,complete(s)) end},
  [434]={"CountPartyMonsAtOrBelowLevel","hh",run=function(s,to,level)
    local count=0
    for _,mon in ipairs(s.p.party) do
      if not mon.egg and mon.level<=s:get(level) then count=count+1 end
    end
    s:set(to,count)
  end},
  -- Where the player last came through a door from.
  [445]={"GetPreviousMapId","h",run=function(s,to) s:set(to,s.p.previousMap or 0) end},
  [452]={"ShowPokemonPicWindow","hh",run=function(s,species,gender)
    species=s:get(species)
    gender=s:get(gender)
    Seen.see(s.p,{species=species,gender=gender})
    Boxes.set(s.game,"picture",{species=species,female=gender==1})
  end},
  [453]={"HidePokemonPicWindow","",run=function(s) s:flush();Boxes.set(s.game,"picture") end},
  [454]={"SetLastTalkedTrainerMovement","",run=keepLooking},
  [465]={"FriendGroupAction",read=function(r)
    local action=r.h()
    if action<=3 then return action,r.h(),r.h() end
    if action~=6 then return action,r.h() end
    return action
  end,run=Groups.run},
  [477]={"NatDexFlagAction","bh",run=function(s,action,to)
    s:set(to,action==2 and s.p.nationalDex==true)
    if action==1 then s.p.nationalDex=true end
  end},
  [480]={"MonHasRibbon","hhh",run=function(s,to,slot,ribbon)
    local mon=s.p.party[s:get(slot)+1]
    s:set(to,mon~=nil and mon.ribbons~=nil and mon.ribbons[tostring(s:get(ribbon))]==true)
  end},
  [481]={"GiveRibbon","hh",run=function(s,slot,ribbon)
    local mon=s.p.party[s:get(slot)+1]
    if not mon then return end
    mon.ribbons=mon.ribbons or {}
    mon.ribbons[tostring(s:get(ribbon))]=true
  end},
  -- Eight wallpapers for the Boxes, then three other rewards.
  [498]={"PrimoPasswordCheck1","hhhhh",run=function(s,to,...)
    local gift=password(s,...)
    if not gift or gift>7 then return s:set(to,255) end
    s.p.wallpapers=s.p.wallpapers or {}
    local key=tostring(gift)
    s:set(to,s.p.wallpapers[key] and 0 or gift+1)
    s.p.wallpapers[key]=true
  end},
  [499]={"PrimoPasswordCheck2","hhhhh",run=function(s,to,...)
    local gift=password(s,...)
    s:set(to,gift and gift>=8 and gift<=10 and gift or 255)
  end},
  [500]={"PCPropLoadAnimation","b",run=findPC},
  [501]={"PCPropPowerOn","b",run=power(true)},
  [502]={"PCPropPowerOff","b",run=power(false)},
  [507]={"CountPCEmptySpace","h",run=function(s,to) s:set(to,540-#s.p.box) end},
  [515]={"AddSpecialGameStat","h",run=function(s,event) Records.score(s.p,event) end},
  [517]={"PartyHasSpecies","hh",run=function(s,species,to) s:set(to,owns(s,s:get(species),true)) end},
  [553]={"RandomChance","bh",run=function(s,chance,to) s:set(to,math.random(0,100)<=math.min(chance,100)) end},
  -- It adds a line to the title's menu that only a wireless gift needs.
  [573]={"SetMysteryGiftActive","",run=nothing},
  [593]={"ShowSaveStats","",run=function(s) Boxes.set(s.game,"stats",true) end},
  [594]={"HideSaveStats","",run=function(s) s:flush();Boxes.set(s.game,"stats") end},
  [598]={"SwapPlayerAndFollowMonPositions","h",run=Companion.swap},
  [622]={"GetObjectFacing","hh",run=function(s,id,to)
    local o=s:actor(id)
    s:set(to,o and index[o.dir] or 0)
  end},
  [730]={"FollowMonIsInactiveOrVisible","h",run=function(s,to) s:set(to,not Companion.visible(s.game)) end},
  [731]={"FollowMonGrowAndShrink","",run=Companion.grow},
  [732]={"FollowMonAddMood","b",run=function(s,mood)
    local mon=s.p.party[Roster.first(s.p) or 0]
    if mon then mon.mood=math.max(-127,math.min(127,(mon.mood or 0)+(mood<128 and mood or mood-256))) end
  end},
  [733]={"FirstAliveMonHasType","bh",run=function(s,type,to)
    local mon=s.p.party[Roster.first(s.p) or 0]
    local personal=mon and Forms.personal(s.cart,mon)
    s:set(to,personal~=nil and (personal:byte(7)==type or personal:byte(8)==type))
  end},
  [734]={"FollowMonJumpOnSpot","b",run=Companion.jump},
  -- Five leaves, and 6 for those made into a crown.
  [825]={"GetShinyLeafCount","hh",run=function(s,slot,to)
    local mon=s.p.party[s:get(slot)+1]
    local count=leaves(mon)
    s:set(to,count==5 and bit.band(mon.shinyLeaves,crown)~=0 and 6 or count)
  end},
  [826]={"TryGiveShinyLeafCrown","h",run=function(s,slot)
    local mon=s.p.party[s:get(slot)+1]
    if leaves(mon)==5 then mon.shinyLeaves=bit.bor(mon.shinyLeaves,crown) end
  end},
  [839]={"SysSetSleepFlag","h",run=nothing}, -- closing the lid
  [840]={"GetMapPokeCenterOrLeagueType","hh",run=function(s,map,to) s:set(to,centers[s:get(map)] or 0) end},
}}
