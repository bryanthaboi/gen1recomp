local Motion = require("src.core.game5.battle.Motion")
local Timing = require("src.core.game5.battle.Timing")
local Capture = require("src.core.game5.battle.Capture")
local Tutorial = require("src.core.game5.battle.Tutorial")
local Sound = {}
local Gauge = require("src.core.game5.battle.Gauge")
local immediate = {heal=1391,run=1386,stats=1351,release=1383}

function Sound.update(b,from,to)
  local a,e=b.audio,b.effect
  if not (a and e) then return end
  -- Snap floating point boundaries consistently even when accelerated.
  local function at(t) return from+1e-8<t and t<=to+1e-8 end
  if a.players then a.players:advance((to-from)*60) end
  if e.move and e.scene then e.scene:sounds(from,to) end
  if e.kind=="hit" then
    if at(Timing.impact(e,b.p.noScene)) then a:effect(1380) end
  elseif e.kind=="enter" then
    for _,mon in ipairs(Motion.members(e)) do
      local lag=Motion.lag(e,mon)
      if not e.wild and at(Motion.throw(e)+lag) then a:effect(1382) end
      if at(Motion.release(e)+lag) then
        if not e.wild then a:effect(1383) end
        a:cry(mon.id)
      end
      if not e.wild and at(Motion.landing(e)+lag) then a:effect(1400) end
    end
  elseif e.kind=="challenge" then
    if at(Motion.challenge) then a:effect(1392) end
    if at(Motion.challenge+17/60) then a:effect(1393) end
  elseif Tutorial[e.kind] then
    local track=Tutorial[e.kind]
    for i=1,#track do
      local finish=track[i+1] and track[i+1][1] or track.duration
      if at((finish-8)/60) then a:effect(0x54d) end
    end
  elseif e.kind=="throw" then
    if at(Capture.launch/60) then a:effect(1382) end
    if at(Capture.open/60) then a:effect(1383) end
    for i,t in ipairs(Capture.bounces) do
      if at(t/60) then a:effect(1387,1,(i==1 and 127 or i==2 and 96 or 64)/127) end
    end
    for i,shake in ipairs(Capture.track(e.critical)) do
      if (e.critical or i<=e.shakes) and at(shake[1]/60) then a:effect(1384) end
    end
    if e.shakes==3 and at(Capture.finish(e.critical)/60) then a:effect(1396) end
  elseif e.kind=="status" then
    if e.changed and not b.p.noScene and at(0) then a:effect(e.up and 1557 or 1558) end
  elseif e.kind=="faint" then
    if at(0) then a:cry(e.target.id,"faint") end
    if at(Motion.sink(e)) then a:effect(1388) end
  elseif e.kind=="exp" then
    if Gauge.fielded(b,e.target) then
      if at(0) then a:effect(1389) end
      if at(b.duration) then a:stopEffect(1389) end
    end
  end
end

function Sound.start(b)
  local a,e=b.audio,b.effect
  if not (a and e) then return end
  if e.kind=="caught" then a:fanfare(1304)
  elseif e.kind=="level" or e.kind=="learn" then
    if e.kind=="level" then
      a:effect(1390)
      if not b.p.noScene then a:effect(1553) end
    end
    a:fanfare(1301)
  elseif immediate[e.kind] then a:effect(immediate[e.kind]) end
  if b.elapsed==0 then Sound.update(b,-1,0) end
end

-- An explicit Start skip still needs one cry or damage cue. Do not
-- replay skipped bounces or move layers together on the next message.
function Sound.finish(b)
  local a,e=b.audio,b.effect
  if not (a and e) then return end
  local t=b.elapsed+1e-8
  if e.move and a.players and t<Timing.impact(e,b.p.noScene) then a.players:stop() end
  if e.kind=="hit" and t<Timing.impact(e,b.p.noScene) then a:effect(1380)
  elseif e.kind=="enter" and t<Motion.release(e) then a:cry(e.target.id)
  elseif e.kind=="exp" and t>0 and t<b.duration then a:stopEffect(1389) end
end

return Sound
