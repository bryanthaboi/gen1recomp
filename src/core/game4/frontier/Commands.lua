-- What the commands of the Frontier's own scripts do, for all five places
-- (frontier_script_commands.c and frontier_script_commands_ext.c). Each takes
-- the task (Script.lua) and its arguments as Opcodes.lua lists them, and
-- answers with nothing to go on at once, true to end the frame, or a function
-- that is asked in every following frame until it says true. The commands of
-- a single place are in its own module.
local Menus = require("src.core.game4.frontier.Menus")
local Records = require("src.core.game4.Records")
local Roster = require("src.core.game4.battle.Roster")
local Save = require("src.core.game4.frontier.Save")
local Script = require("src.core.game4.frontier.Script")
local Sound = require("src.core.game4.field.Sound")
local Transition = require("src.core.game4.frontier.Transition")
local BrainIntro = require("src.core.game4.frontier.BrainIntro")
local Videos = require("src.core.game4.recorder.Save")
local C = {}
local HERO, NOBODY = 0xEEEE, 0xEEEF -- the player, and somebody on another system

local function nothing() end
local function finished(t) return t.app:faded() end
local function connected() return true end -- nobody else is there

-- ------- the script itself

C.Nop=nothing
function C.End(t) t:stop() end
function C.Exit(t) t:stop() t.app:leave() end
-- Another room, with these scripts or with others.
function C.ChangeMode(t,room) t.app:change(room) return function() return true end end
function C.ChangeModeWithTask(t,room,entry) t.app:change(room,entry) t:stop() end
function C.Wait(t,frames,var)
  t:set(var,frames)
  return function()
    t:set(var,t:var(var)-1)
    return t:var(var)==0
  end
end
function C.SetVar(t,var,value) t:set(var,value) end
function C.CopyVar(t,var,from) t:set(var,t:var(from)) end
function C.AddVar(t,var,value) t:set(var,t:var(var)+value) end
function C.SubVar(t,var,value) t:set(var,t:var(var)-value) end
local function compare(t,a,b) t.compared=a<b and 0 or a==b and 1 or 2 end
C.CompareVarToValue=compare
function C.CompareVarToVar(t,a,b) compare(t,t:var(a),t:var(b)) end
local holds={[0]={[0]=true},{[1]=true},{[2]=true},{[0]=true,[1]=true},{[1]=true,[2]=true},{[0]=true,[2]=true}}
function C.GoTo(t,at) t:jump(at) end
function C.GoToIf(t,how,at) if holds[how][t.compared] then t:jump(at) end end
function C.Call(t,at) t:call(at) end
function C.CallIf(t,how,at) if holds[how][t.compared] then t:call(at) end end
function C.Return(t) t:back() end

-- ------- messages

function C.PrintMessageInstant(t,id) t.app:say(t:text(id),{speed="now"}) end
function C.PrintMessage(t,id)
  t.app:say(t:text(id))
  return function() return t.app:said() end
end
function C.PrintMessageCanSpeedUp(t,id)
  t.app:say(t:text(id),{quick=true})
  return function() return t.app:said() end
end
function C.CloseMessage(t) t.app.text=nil end
-- What a trainer of theirs says, for the commands of the five places.
function C.say(t,text)
  t.app:say(text or "",{quick=true})
  return function() return t.app:said() end
end

function C.FadeScreen(t,steps,frames,way,color)
  t.app:fade(steps*frames,way==0,color==0x7FFF and "white" or color==0xFFFF and "last" or "black")
end
function C.WaitFade() return finished end

-- ------- menus

local function opens(list,std)
  return function(t,x,y,first,cancel,var)
    local app=t.app
    local bank=std and Menus.std or t.system.bank
    t:set(var,Menus.waiting)
    t.menuVar,t.menuBank=var,bank
    app.menu=Menus.menu(app.screen,{x=x,y=y,first=first,cancel=cancel==1,list=list,
      say=function(id) app:say(t:text(id,bank),{speed="now"}) end})
    return true
  end
end
C.MenuInitStdGmm,C.MenuInit=opens(false,true),opens(false)
C.ListMenuInitStdGmm,C.ListMenuInit=opens(true,true),opens(true)
function C.MenuItemAdd(t,id,value) t.app.menu:add(t:text(id,t.menuBank),value) end
function C.MenuItemAddWithDescription(t,id,hint,value) t.app.menu:add(t:text(id,t.menuBank),value,hint) end
C.ListMenuItemAdd=C.MenuItemAddWithDescription
local function exec(t)
  local app,menu=t.app,t.app.menu
  menu.busy=function() return not app:faded() end
  menu:show()
  return function()
    if app.menu==menu then
      if not menu.result then return end
      t:set(t.menuVar,menu.result)
      app.menu=nil
    end
    return true
  end
end
C.MenuExec,C.ListMenuExec=exec,exec
function C.ListMenuCancel(t)
  local app=t.app
  if app.menu then
    app.menu=nil
    t:set(t.menuVar,Menus.cancel)
  end
  return true
end
function C.MenuSetAlignRight(t,on) t.app.menu.right=on==1 return true end
function C.MenuSetAlignBottom(t,on) t.app.menu.bottom=on==1 return true end
function C.YesNo(t,var,first)
  local app=t.app
  app.menu=Menus.ask(app.screen,first,t:text(42,Menus.std),t:text(43,Menus.std))
  local ask=app.menu
  return function()
    if not ask.result then return end
    t:set(var,ask.result)
    app.menu=nil
    return true
  end
end

-- ------- people

function C.LoadObjectGfx(t,at)
  t:aside(at,function()
    while true do
      local id=t:value()
      if id==Script.finish then return end
      local set=t:byte()
      if id==HERO then t.app.room:gfx(t.app:hero(),set)
      elseif id~=NOBODY then t.app.room:gfx(id,set) end
    end
  end)
end
function C.RemoveObjectGfx(t,id) t.app.room:dropGfx(id) end
function C.CreateObjects(t,at)
  t:aside(at,function()
    while true do
      local id=t:value()
      if id==Script.finish then return end
      local o={id=id,sprite=t:value(),dir=t:byte(),x=t:half()-8,y=t:half()-16,visible=t:byte()~=0}
      t:byte()
      local slot
      if o.sprite==HERO then o.sprite,slot=t.app:hero(),32
      elseif o.sprite==NOBODY then t:byte() o.sprite=t.app:hero() end
      t.app.room:add(o,slot)
    end
  end)
end
function C.DeleteObject(t,id) t.app.room:remove(id) end
function C.SetObjectVisible(t,id,on) t.app.room:show(id,on~=0) end
C.Dummy39=nothing
function C.ApplyMovement(t,id,at) t.app.room:walk(id,Script.steps(t,at)) end
local function still(t) return t.app.room.walking==0 end
function C.WaitMovement() return still end
function C.ClearObjectMovement(t,id) t.app.room:look(id) end
function C.SetObjectLookAround(t,id,dir,side,wait) t.app.room:look(id,dir,side,wait) end
function C.GetPlayerSpriteId(t,var) t:set(var,t.app:hero()) end

-- ------- loose pictures

C.LoadSpriteResources,C.UnloadSpriteResources=nothing,nothing
function C.CreateSprites(t,at)
  t:aside(at,function()
    while true do
      local kind=t:value()
      if kind==Script.finish then return end
      local x,y,draw,active=t:value(),t:value(),t:value(),t:byte()
      t.app.room:addProp(t:byte(),kind,x,y,draw,active==1)
    end
  end)
end
function C.DeleteSprite(t,slot) t.app.room.props[slot]=nil end
function C.SetSpriteDrawFlag(t,slot,on) t.app.room:prop(slot).draw=on~=0 end
function C.SetSpriteFlip(t,slot) t.app.room:prop(slot).flip=true end
function C.SetSpriteTranslucent(t,slot,on) t.app.room:prop(slot).glass=on~=0 end
function C.StartSpriteAnim(t,slot,seq) t.app.room:runProp(slot,seq) end
function C.StopSpriteAnim(t,slot) t.app.room:prop(slot).active=false end
function C.WaitSpriteAnim(t,slot) return function() return not t.app.room:propRuns(slot) end end

-- ------- effects

function C.CreateParticleSystem(t,slot,member) t.app.room:particles(slot,member) end
function C.DestroyParticleSystem(t,slot) t.app.room.lights[slot]=nil end
function C.CreateParticleEmitter(t,slot,resource) t.app.room:emit(slot,resource) end
function C.WaitParticles(t) return function() return not t.app.room:sparkling() end end
function C.CreatePartyMonSprite(t,slot,x,y,id)
  t.app.room:addMon(id-50000,assert(t.app.p.party[slot+1],"no such party member"),x,y,0,8,0)
end
function C.DeleteMonSprite(t,id) t.app.room.mons[id-50000]=nil end
function C.ShakeMap(t,x,y,interval,count) t.app.room:shakes(x,y,interval,count) end
function C.WaitShakeMap(t) return function() return not t.app.room.shake end end
function C.SetWindowDelayed(t,left,top,right,bottom,delay,on)
  t.app.room:windowLater({left,top,right,bottom},delay,on==1)
end
function C.WaitWindowDelayed(t) return function() return not t.app.room.windowTask end end
function C.BattleTransition(t,kind)
  t.app:music(1117)
  local show=Transition.new(t.app,kind)
  t.app.effect=show
  return function()
    if not show:step() then return end
    t.app.effect=nil
    return true
  end
end
function C.BrainIntro(t,brain)
  t.app:music(BrainIntro.music)
  local show=BrainIntro.new(t.app,brain)
  t.app.effect=show
  return function()
    if not show.over then return end
    t.app.effect=nil
    return true
  end
end

-- ------- sounds

function C.PlaySE(t,id) Sound.effect(t.app.game,id) end
function C.StopSE(t,id)
  local audio=t.app.game.audio
  if audio and audio.stopEffect then audio:stopEffect(id) end
end
function C.WaitSE(t,id)
  local audio=t.app.game.audio
  return function() return not (audio and audio.effectPlaying and audio:effectPlaying(id)) end
end
function C.PlayFanfare(t,id)
  local audio=t.app.game.audio
  if audio and audio.fanfare then audio:fanfare(id) end
end
function C.WaitFanfare(t)
  local audio=t.app.game.audio
  return function() return not (audio and audio.fanfarePlaying and audio:fanfarePlaying()) end
end
function C.PlayBGM(t,id) t.app:music(id) end
function C.StopBGM(t)
  local audio=t.app.game.audio
  if audio and audio.stopMusic then audio:stopMusic() end
end

-- ------- buttons and chance

function C.Random(t,var,max)
  t:set(var,t.app:roll()%max)
  return true
end
local function pressed(t)
  local keys=t.app.keys
  return keys.a or keys.b or keys.touch
end
function C.WaitButton() return function(t) return pressed(t) and true end end
function C.WaitButtonOrDelay(t,frames)
  t.data[0]=frames
  return function()
    if pressed(t) then return true end
    t.data[0]=(t.data[0]-1)%65536
    return t.data[0]==0
  end
end
function C.Dummy60() return true end

-- ------- the save

function C.HealParty(t) Roster.heal(t.app.cart,t.app.p) end
function C.SetSaveVar(t,var,value) t.app.p.vars[tostring(var)]=value end
function C.GetSaveVar(t,var,to) t:set(to,t.app.p.vars[tostring(var)] or 0) end
function C.IncGameStat(t,id) Records.add(t.app.p,id) end
function C.AddGameStat(t,id,n) Records.add(t.app.p,id,n) end
function C.AddGameScore(t,event) Records.score(t.app.p,event) end
function C.CheckPlayerOrPartnerVersion0(t,var) t:set(var,0) end
function C.SaveGameNormal(t) t.app:save() end
function C.SaveGameAsync(t)
  t.app:save()
  return function() return true end
end
C.SaveWipeExtraChunks=nothing -- all of the save is there from the start
function C.CheckExtraSaveChunksExist(t,var) t:set(var,1) end
function C.HallUpdateSpeciesRecord(t,var) t:set(var,0) end
function C.GetBattlePoints(t,var) t:set(var,Save.points(t.app.p)) end
function C.GiveBattlePoints(t,n)
  Records.add(t.app.p,69,n)
  Save.give(t.app.p,n)
end
function C.TakeBattlePoints(t,n)
  Records.add(t.app.p,70,n)
  Save.take(t.app.p,n)
end

-- Battle Videos. app.record is open while a room keeps its battles, and holds
-- the last one that was fought (see Fight.launch and battle/Recording.lua).
function C.CreateBattleRecord(t) t.app.record=t.app.record or {} end
function C.DeleteBattleRecord(t) t.app.record=nil end
function C.SaveBattleRecord(t,place,mode,streak,var)
  local app=t.app
  local ok=Videos.keep(app.p,app.record and app.record.video,place,mode,streak,function() return app:save() end)
  return function() t:set(var,ok) return true end
end
function C.PlayBattleRecord() return true end -- no script uses it
function C.CheckBattleRecordSlotValid(t,var) t:set(var,Videos.video(t.app.p)~=nil) end
-- Trainers that think in ways only later games have can't be played back.
function C.CheckBattleRecordAiFlagsValid(t,var)
  t:set(var,(t.app.record and t.app.record.flags or 0)<=320)
end

-- ------- names

function C.BufferItemName(t,slot,item) t:buffer(slot,t:text(item,222)) end
function C.BufferInt(t,slot,value) t:buffer(slot,value) end
function C.BufferPlayersName(t,slot) t:buffer(slot,t.app.p.name) end
C.BufferPartnersName=C.BufferPlayersName
function C.BufferMoveName(t,slot,move) t:buffer(slot,t:text(move,750)) end
function C.BufferSpeciesName(t,slot,species) t:buffer(slot,t:text(species,237)) end
function C.BufferTypeName(t,slot,kind) t:buffer(slot,t:text(kind,735)) end
function C.BufferRivalsName(t,slot) t:buffer(slot,t.app.p.rivalName) end

-- ------- somebody on another system. There is nobody.

function C.LinkSync() return connected end
C.ClearLinkSyncPackets,C.AddWaitingIcon,C.RemoveWaitingIcon=nothing,nothing,nothing
C.ExitClubLink,C.LinkSyncOrAbort=C.LinkSync,C.LinkSync
C.UpdateWifiFriendDate,C.SetWifiContinuousSend,C.Dummy200=nothing,nothing,nothing
C.Dummy150,C.Dummy199=nothing,nothing
function C.GetSyncAborted(t,var) t:set(var,0) return true end
function C.ClearSyncAborted() return true end

-- No script asks for the player's name again.
function C.LaunchNamingScreen() return true end

-- The commands of each place. Nobody may take one that is here already.
for _,name in ipairs({"Tower","Factory","Hall","Castle","Arcade"}) do
  for command,run in pairs(require("src.core.game4.frontier."..name).commands or {}) do
    assert(C[command]==nil or command=="HallUpdateSpeciesRecord","two of "..command)
    C[command]=run
  end
end
return C
