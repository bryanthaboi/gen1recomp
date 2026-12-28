-- Teaching, forgetting and renaming: 173, 352, 353, 355, 394, 395, 397, 466 to
-- 469, 483 and 497.
-- Pokémon count from 0 in the party, and so do their moves.
local Identity=require("src.core.game4.Identity")
local Relearner=require("src.core.game4.MoveRelearner")
local Roster=require("src.core.game4.battle.Roster")

local function member(s,slot) return s.p.party[s:get(slot)+1] end

-- A screen takes over until it closes itself with an answer. The script has
-- faded out before, and fades in again afterwards.
local function open(s,build)
  local game,result=s.game,nil
  s:flush()
  game.fieldPanel=true
  game.menu=build(function(value) game.menu,result=nil,value end)
  coroutine.yield("task",{update=function() return true end})
  return result
end
local function forget(s,slot,move)
  local record=member(s,slot)
  s.forget=open(s,function(done)
    return require("src.core.game4.ForgetMove").new(s.game,record,move,done)
  end)
end
local function teach(s,slot,move)
  local record=member(s,slot)
  s.taught=open(s,function(done) return Relearner.new(s.game,record,move,done) end)
end
-- Slot 4 is the button that keeps them all.
local function chosen(s,to,none) s:set(to,s.forget and s.forget-1 or none) end

return {ops={
  -- Task_NamingScreen: 1 means that the name stayed as it was, left empty or
  -- typed again. The name of the species is no nickname. 255 is the Pokémon
  -- caught in the Bug-Catching Contest.
  [173]={"NicknameInput","hh",run=function(s,slot,to)
    local contest=s.p.contest
    local record=s:get(slot)==255 and contest and contest.caught or member(s,slot)
    if not record then return end
    s:flush()
    local species=s.game.dialogue:message(237,record.species)
    local name=coroutine.yield("name","pokemon",record)
    local same=not name or name==(record.nickname or species)
    if not same then record.nickname=name~=species and name or nil end
    s:set(to,same)
  end},
  -- The Day Care asks with 0, for the whole summary. Its party screen here has
  -- a summary of its own and never lets it.
  [352]={"PokemonSummaryScreen","bhh",run=function(s,mode,slot,move)
    s.forget=nil
    if mode==1 then forget(s,slot,s:get(move)) end
  end},
  [353]={"GetMoveSelection","bh",run=function(s,_,to) chosen(s,to,4) end},
  -- 0 is the player's own. Only the lower half of the number is compared.
  [355]={"PartyMonIsMine","hh",run=function(s,slot,to)
    s:set(to,(member(s,slot).otId or s.p.trainerId)%65536~=s.p.trainerId%65536)
  end},
  [394]={"OpenLearnForgetMove","h",run=function(s,slot) forget(s,slot) end},
  [395]={"GetLearnForgetMoveResult","h",run=function(s,to) chosen(s,to,255) end},
  -- The moves after it close up, each with its PP.
  [397]={"MonForgetMove","hh",run=function(s,slot,at)
    local record=member(s,slot)
    local id=table.remove(record.moves,s:get(at)+1)
    if not id then return end
    if record.pp then record.pp[tostring(id)]=nil end
    if record.ppUps then record.ppUps[tostring(id)]=nil end
  end},
  [466]={"MonHasRelearnableMoves","hh",run=function(s,to,slot)
    s:set(to,#Relearner.moves(s.cart,member(s,slot))>0)
  end},
  [467]={"MoveRelearnerInit","h",run=function(s,slot) teach(s,slot) end},
  [468]={"MoveTutorInit","hh",run=function(s,slot,move) teach(s,slot,s:get(move)) end},
  [469]={"MoveRelearnerGetResult","h",run=function(s,to) s:set(to,s.taught or 255) end},
  [483]={"GetEVTotal","hh",run=function(s,to,slot)
    local evs,total=member(s,slot).evs,0
    if Identity.validEvs(evs) then for _,v in ipairs(evs) do total=total+v end end
    s:set(to,total)
  end},
  [497]={"GetMonTypes","hhh",run=function(s,first,second,slot)
    local mon=Roster.mon(s.cart,member(s,slot))
    s:set(first,mon.primary);s:set(second,mon.secondary)
  end},
}}
