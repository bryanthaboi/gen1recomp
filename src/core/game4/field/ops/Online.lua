local Chat=require("src.core.game4.field.Chat")
local Geonet=require("src.core.game4.field.Geonet")
local Forms=require("src.core.game4.Forms")
local Inventory=require("src.core.game4.Inventory")
local LinkList=require("src.core.game4.field.LinkList")
local LinkRules=require("src.core.game4.field.LinkRules")
local Maps=require("src.core.game4.Maps")
local Movement=require("src.core.game4.field.Movement")
local Notice=require("src.core.game4.field.Notice")
local UnionRoom=require("src.core.game4.field.UnionRoom")
local WifiClub=require("src.core.game4.field.WifiClub")
local Club=require("src.core.game4.club.Club")
local Gts=require("src.core.game4.gts.App")
local WifiPlaza=require("src.core.game4.plaza.App")
local Recorder=require("src.core.game4.recorder.App")

-- What the server must offer for a desk to connect: the GTS by its map, the
-- others by what they open.
local desks={[207]="gts",[265]="rooms",[516]="plaza"}
local terminals={[2]="videos",[3]="videos",[4]="rankings",[5]="dressup",[6]="boxes"}
local entering,desk=40,0x8005

-- open(done) puts up a screen of its own, and the script goes on when that
-- calls done.
local function screen(s,open)
  s:flush()
  local result
  open(function(value) result=value end)
  coroutine.yield("wait",0)
  return result
end

local function lists(hosting)
  return function(s,kind,course,_,to)
    s:set(to,screen(s,function(done)
      local game=s.game
      game.menu=LinkList.new(game,hosting,s:get(kind),s:get(course),function(result)
        game.menu=nil
        done(result)
      end)
      game.fieldPanel=true
    end))
  end
end

local GRISEOUS_ORB=Forms.GRISEOUS_ORB
-- CommSanitizeParty: nobody meets another player in one of the forms that the
-- first games didn't have, or with a Griseous Orb.
local function plain(s,to)
  local p=s.p
  local orbs=0
  for _,mon in ipairs(p.party) do if mon.item==GRISEOUS_ORB then orbs=orbs+1 end end
  if orbs>0 and not Inventory.add(p,GRISEOUS_ORB,orbs) then return s:set(to,255) end
  for _,mon in ipairs(p.party) do
    if mon.item==GRISEOUS_ORB then mon.item=nil end
    if (mon.form or 0)>0 then
      if mon.species==487 then Forms.held(s.cart,mon)
      elseif not Forms.rotom(s.cart,mon,0,0) then Forms.fold(s.cart,mon) end
    end
  end
  s:set(to,0)
end

-- Saving in the middle of a script. Its own message says how it went.
local function save(s,to)
  local game=s.game
  game.saveDesk=true
  local ran,ok=pcall(game.save,game)
  game.saveDesk=nil
  if not ran then error(ok,0) end
  game.toastTimer=0
  if not ok then
    Notice.release(s)
    if game.dialog then coroutine.yield("wait",0) end
  end
  s:set(to,ok and 1 or 0)
end

local function say(s,index) s:message(s.bank,s:get(index)%256) end
local function none() end
local function answer(value) return function(s,to) s:set(to,value) end end

local ops={
  [47]={"NPCMsgVar","h",run=say},
  [592]={"NonNPCMsgVarAutoScroll","h",run=say},

  -- the wireless club
  [226]={"CommClubJoin","hhhh",run=lists(false)},
  [227]={"CommClubHost","hhhh",run=lists(true)},
  [257]={"LinkSyncAndWait","h",run=none}, -- waits only for a second player
  [283]={"CommClubExit","",run=function() coroutine.yield("wait",10/Movement.rate) end},
  [451]={"GetLocalNetId","h",run=answer(0)},
  [584]={"PartyLegalCheck","h",run=answer(0)}, -- asks about damaged records
  [689]={"CommSanitizeParty","h",run=plain},
  [359]={"PartyCountEgg","h",run=function(s,to)
    local count=0
    for _,mon in ipairs(s.p.party) do if mon.egg then count=count+1 end end
    s:set(to,count)
  end},
  [707]={"CheckMonSeen","hh",run=function(s,species,to) s:set(to,s.p.seen[tostring(s:get(species))]==true) end},
  [841]={"MultichoiceSetAnchorRight","b",run=none}, -- every list is at the right

  -- the Cups
  [798]={"BufferRulesetName","h",run=function(s,index) s.buffers[1]=LinkRules.name(s.game,index) end},
  [799]={"BufferBattleRegulationName","h",run=function(s,index) s.buffers[1]=LinkRules.name(s.game,s:get(index)) end},
  [800]={"SetActiveBattleRegulation","h",run=none}, -- only the battle asks for it
  [801]={"ShowBattleRegulationWindow","h",run=function(s,index)
    -- WaitABPress always follows. The window waits for that button itself.
    screen(s,function(done) LinkRules.show(s.game,s:get(index),done) end)
  end},
  [802]={"HideBattleRegulationWindow","",run=none},
  [803]={"CheckPartyBattleRegulation","hh",run=function(s,index,to)
    index=s:get(index)
    local result,number=LinkRules.check(s.cart,index,s.p.party)
    if result>0 then s.buffers[1],s.buffers[2]=LinkRules.name(s.game,index),tostring(number) end
    s:set(to,result)
  end},
  [837]={"CheckHasLinkBattleRuleset","h",run=answer(0)}, -- a sixth Cup came by wireless

  -- saving
  -- 0 another game's save, 1 none yet, 2 many Boxes have changed, 3 as usual.
  -- The port has a slot for each game, and writes Boxes like anything else.
  [253]={"GetSaveFileState","h",run=function(s,to) s:set(to,s.game.hasSave and 3 or 1) end},
  [254]={"SaveGameNormal","h",run=save},
  [345]={"AddWaitingIcon","",run=function(s)
    Notice.hold(s)
    Notice.busy(s.game,true)
  end},
  [346]={"RemoveWaitingIcon","",run=function(s)
    Notice.busy(s.game)
    if not s.keep then Notice.release(s) end
  end},
  [348]={"WaitButtonOrDelay","h",run=function(s,ticks) s.keep=nil;Notice.wait(s,s:get(ticks)) end},
  -- These hold whoever walks about. Nobody walks during a script, but it is
  -- the first sign that "Saving..." waits for no button.
  [512]={"PlayerMovementSavingSet","",run=function(s) s.keep=true;Notice.hold(s) end},
  [513]={"PlayerMovementSavingClear","",run=none},
  [579]={"SyncMapObjectsToSave","",run=none}, -- they are read when the game is saved
  [641]={"SaveWipeExtraChunks","",run=none},
  [642]={"CheckExtraSaveChunksExist","h",run=answer(1)},

  -- the Global Terminal and the Wi-Fi Club
  [165]={"OpenGts","hh",run=function(s,connected,to)
    if s:get(connected)~=WifiClub.connected then return s:set(to,0) end
    s:set(to,screen(s,function(done) Gts.open(s.game,done) end))
  end},
  [166]={"OpenWifiClubWithResult","h",run=function(s,to)
    s:set(to,screen(s,function(done) WifiClub.open(s.game,done,s.bank==entering and terminals[s:get(desk)] or s.bank~=entering and desks[s.p.map]) end))
  end},
  [450]={"OpenGeonetGlobe","",run=function(s) screen(s,function(done) Geonet.open(s.game,done) end) end},
  [152]={"OpenWifiClub","",run=function(s)
    if screen(s,function(done) WifiClub.open(s.game,done,"friends") end)~=WifiClub.connected then return end
    screen(s,function(done) Club.open(s.game,done) end)
  end},
  [564]={"CheckHasWifiProfile","h",run=function(s,to) s:set(to,Club.kept(s.game).code and 1 or 0) end},
  [565]={"CountWifiFriends","h",run=function(s,to) s:set(to,#Club.kept(s.game).list) end},
  [662]={"LaunchGlobalTerminal","hhh",run=function(s,mode,connected,to)
    mode=s:get(mode)
    if s:get(connected)~=WifiClub.connected or not terminals[mode] then return s:set(to,0) end
    screen(s,function(done) Recorder.open(s.game,done,mode) end)
    s:set(to,1)
  end},
  [663]={"LaunchWiFiPlaza","h",run=function(s,connected)
    if s:get(connected)==WifiClub.connected then screen(s,function(done) WifiPlaza.open(s.game,done) end) end
  end},
  [691]={"CheckPlazaLoginTimeElapsed","h",run=answer(1)}, -- nobody has just left the Plaza
  [671]={"SetFavoriteMon","",run=function(s)
    local mon=s.p.party[1]
    if mon then s.p.favourite={species=mon.species,form=mon.form or 0,egg=mon.egg==true} end
  end},
  [681]={"EditBattleGreeting","h",run=function(s,to)
    local line=screen(s,function(done) Chat.write(s.game,nil,done,true) end)
    if line then s.p.greeting=line end
    s:set(to,line~=nil)
  end},

  -- the Union Room
  [260]={"GetUnionRoomOwnChatMsg","h",run=function(s,to) s:set(to,UnionRoom.answer(s)) end},
  [262]={"UnionRoomRefuseJoins","",run=none},
  [263]={"UnionRoomResumeSearch","",run=none},
  [270]={"UnionRoomRestoreObjects","",run=UnionRoom.empty},
  [286]={"EnterUnionRoom","",run=function(s)
    s:flush()
    coroutine.yield("task",UnionRoom.enter(s.game))
  end},
}

for op,row in pairs({
  [151]={"StartPalPadRegistration",""},[159]={"OpenDrawingSession",""},[160]={"OpenLinkTrainerCard",""},
  [161]={"OpenWirelessTrade",""},[162]={"OpenRecordMixing",""},[230]={"LinkBattle",""},
  [252]={"OpenTrainerCardSignature",""},[261]={"UnionRoomSetActivity","h"},
  [264]={"BufferUnionRoomPartnerLanguage","h"},[265]={"FieldCommRegisterCommands",""},
  [266]={"UnionRoomRequestLeaveAll",""},[267]={"GetUnionRoomTalkMsg","hh"},
  [268]={"GetUnionRoomPlayerActivity","h"},[269]={"UnionRoomWaitJoinStatus","h"},
  [271]={"UnionRoomSendTalkResponse","hh"},[272]={"UnionRoomWaitTalkChoice","h"},
  [273]={"UnionRoomWaitTalkReply","h"},[274]={"UnionRoomRequestJoinPlayer","hh"},
  [284]={"CommClubStartCardExchange",""},[350]={"UnionRoomBattlePartySelect",""},
  [448]={"WarpToColosseum","hhhhh"},[449]={"ReturnFromColosseum",""},
  [576]={"GetUnionRoomPartnerHometownMsg2","h"},[585]={"MultichoiceShowUnionRoom",""},
  [586]={"GetUnionRoomBattleCancel","h"},[587]={"CommClubLinkExit",""},
  [629]={"RunSpinTradeFlow",""},[630]={"CheckUnionRoomPartnerVersionNotDummy","h"},
}) do
  ops[op]={row[1],row[2],run=none}
end

-- Two desks lead to places of their own. A script stays silent while one of its
-- commands is missing, so without those places nobody is sent there.
if not Maps[UnionRoom.map] then ops[286]=nil end
if not Maps[516] then ops[691]=nil end

return {ops=ops}
