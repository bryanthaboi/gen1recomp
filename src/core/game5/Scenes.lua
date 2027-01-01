-- Story scripts pause while scene clocks advance. The field animation
-- owns actor positions, independent of player movement and collision.
local Scenes = {}
local releaseCues = {{52,1382},{112,1387},{138,1383},{209,2037}}

function Scenes.timed(g,mode,duration)
  g.mode,g.since,g.duration=mode,g.time,duration
  coroutine.yield()
  g.duration=nil
end

-- Outgoing shots block the script until both LCDs are covered. The new
-- shot can then animate under the reveal (a door, the camera, or actors).
function Scenes.cover(g,view,ticks,white,hold)
  g.reveal=nil
  g.cover={view=view,white=white,fade=ticks/60}
  Scenes.timed(g,"fade",(ticks+(hold or 0))/60)
  g.cover=nil
end

function Scenes.reveal(g,ticks,white)
  g.reveal={start=g.time,duration=ticks/60,white=white}
end

function Scenes.brightness(g)
  if g.blackHold then return g.blackHold=="white",1 end
  if g.cover then
    return g.cover.white,math.max(0,math.min(16,math.floor((g.time-(g.cover.start or g.since))*16/g.cover.fade+1e-6)))/16
  end
  local r=g.reveal
  if r then
    return r.white,math.max(0,16-math.floor((g.time-r.start)*16/r.duration+1e-6))/16
  end
  return false,0
end

function Scenes.receive(g,item)
  g.receiving,g.field.hideActors=item,true
  Scenes.timed(g,"receive",require("src.core.game5.Receive").duration)
  g.receiving,g.field.hideActors=nil,nil
end

-- Script command 0xaa waits on the music player. The audio service
-- measures this in game time and the muted case completes immediately.
function Scenes.waitFanfare(g)
  if g.audio:fanfarePlaying() then
    g.mode="fanfare"
    coroutine.yield()
  end
end

function Scenes.release(g)
  g.mode,g.releaseTime,g.minccino="release",0,true
  coroutine.yield()
  g.releaseTime=nil
end

function Scenes.field(g,name)
  g.mode,g.walkScene="walkscene",name
  g.field:animate(g.player,name,0)
  coroutine.yield()
  g.walkScene=nil
end

function Scenes.gift(g,letter)
  g.mode,g.giftTime,g.letter="gift",0,letter
  coroutine.yield()
  g.mode="letter"
  coroutine.yield()
  g.audio:effect(1356)
  g.mode="gift"
  coroutine.yield()
  g.letter,g.giftTime=nil,nil
end

local locked={credits=true,creditWait=true,summit=true,castleRise=true,departure=true,cutin=true,waterfall=true,evolution=true,
  cruise=true,leagueStatue=true,gate=true,castleDemo=true,musical=true,board=true,railMap=true,diploma=true,testResult=true,stage=true}
function Scenes.active(mode)
  return mode=="release" or mode=="gift" or mode=="letter" or mode=="walkscene"
    or mode=="wipe" or mode=="season" or mode=="aerial" or mode=="receive" or mode=="saving"
    or mode=="fanfare" or mode=="fade" or mode=="startrow" or mode=="encounter"
    or mode=="takeball" or mode=="closeText" or mode=="drawbridge" or mode=="coaster" or mode=="stone"
    or locked[mode]==true
end

-- No button shortens a walk, a wait or a fade on the cartridge.
local whole={walkscene=true,wipe=true,fade=true,takeball=true,closeText=true}
function Scenes.plays(mode) return whole[mode]==true end

function Scenes.update(g,dt,skip)
  if g.mode=="credits" then
    if dt>0 and not skip then g:updateCredits(dt) end
  elseif g.mode=="musical" then
    if dt>0 and not skip then g:updateMusical(dt) end
  elseif g.duration then
    local elapsed=g.time-g.since
    if g.roadTrack then require("src.core.game5.script.Road").update(g) end
    if g.mode=="aerial" and elapsed>=16 and elapsed-dt<16 then g.audio:fadeMusic(0,30) end
    local skippable=g.mode~="drawbridge" and g.mode~="coaster" and g.mode~="stone"
      and not locked[g.mode] and not g.roadTrack and not g.scriptBanner and not (g.field and (g.field.castleEffect or g.field.release))
    if elapsed+1e-8>=g.duration or (skip and skippable) then g:resume() end
  elseif g.mode=="coaster" then
    -- Input can request a skip with dt=0. Only poll the paired switch
    -- animations on a field tick, never on a button press.
    if not skip and dt>0 and g.field.coasterSwitch then g:resume() end
  elseif g.mode=="fanfare" then
    if skip or not g.audio:fanfarePlaying() then g:resume() end
  elseif g.mode=="walkscene" then
    local pose=g.field:pose(g.player)
    local before=pose.time
    local done=g.field:animate(g.player,g.walkScene,skip and 60 or dt)
    if not skip and pose.fall then
      if before==0 then g.audio:effect(0x681) end
      if done then g.audio:effect(0x682) end
    end
    if not skip and pose.markTime and before<=pose.markTime and pose.time>pose.markTime then
      g.audio:effect(pose.markSound)
    end
    if not skip and pose.jumpStart then
      if before<=pose.jumpStart and pose.time>pose.jumpStart then g.audio:effect(0x55e) end
      if before<pose.jumpEnd and pose.time>=pose.jumpEnd then g.audio:effect(0x67b) end
    end
    -- Use the same door boundaries as the field renderer. A
    -- skipped scene should not play several movement sounds together.
    if not skip and pose.doorTime then
      if before<pose.doorTime and pose.time>=pose.doorTime then g.audio:effect(1669) end
      if pose.doorClose and before<pose.doorClose and pose.time>=pose.doorClose then
        g.audio:effect(1670)
      end
    end
    if done then g:resume() end
  elseif g.mode=="release" then
    local prev=g.releaseTime
    local t=skip and 277/60 or prev+dt
    g.releaseTime=t
    for _,cue in ipairs(releaseCues) do
      if not skip and prev<cue[1]/60 and t>=cue[1]/60 then g.audio:effect(cue[2]) end
    end
    if prev<224/60 and t>=224/60 then g.audio:cry(572) end
    if t>=277/60 then g:resume() end
  elseif g.mode=="board" then
    -- Overlay 48 +0x1660 closes the view on Left, Right, Down or B.
    local Input=require("src.core.Input")
    for _,button in ipairs({"left","right","down","b"}) do skip=skip or Input:isDown(button) end
    if skip then g:resume() end
  elseif g.mode=="railMap" then
    if skip and require("src.core.game5.script.Trains").ready(g) then g:resume() end
  elseif g.mode=="diploma" then
    if skip and require("src.core.game5.script.Diploma").ready(g) then g:resume() end
  elseif g.mode=="testResult" then
    if skip and require("src.core.game5.script.Institute").ready(g) then g:resume() end
  elseif g.mode=="letter" then
    if skip then g:resume() end
  elseif g.mode=="gift" then
    local Gift=require("src.core.game5.Gift")
    local prev=g.giftTime
    local stop=prev<Gift.pause and Gift.pause or Gift.duration
    local t=skip and stop or math.min(prev+dt,stop)
    g.giftTime=t
    if not skip then
      if prev<Gift.sound1 and t>=Gift.sound1 then g.audio:effect(1956) end
      if prev<Gift.sound2 and t>=Gift.sound2 then g.audio:effect(1957) end
    end
    if t==stop then g:resume() end
  end
end

return Scenes
