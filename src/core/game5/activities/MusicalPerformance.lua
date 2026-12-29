-- One offline performance. Keep the cast and all pending inputs outside
-- the save. Only the completed judging result belongs to this trainer.
local Judging=require("src.core.game5.activities.MusicalJudging")
local Results=require("src.core.game5.activities.MusicalResults")
local View=require("src.core.game5.activities.MusicalView")
local Performance={}
local missing="Missing or damaged Musical data. Please re-import Black."
local effects={[0]=0x631,0x632,0x633,0x5e6,0x634}

local function roll(n) return math.random(n)-1 end

local function prepare(g,show,mon,outfit,total)
  local archive=g.cart:archive("a/1/1/"..show)
  local program,stream=archive.member(0),archive.member(2)
  assert(program:byte(7)==show-1)
  local rows=g.cart:archive("a/0/4/5").member(101)
  local stage=assert(Judging.new(program,stream,rows,outfit,total,roll))
  stage.actors[stage.player].species=mon.id
  stage.names={}
  for i=0,3 do
    stage.names[i]=i==stage.player and g.battle:label(mon) or g.battle:name(stage.actors[i].species)
  end
  stage.show,stage.mon,stage.outfit=show,mon,outfit
  stage.appeals,stage.fraction,stage.sounds=0,0,{}
  stage.track=g.track
  stage.onUse=function(index,_,prop)
    if index==stage.player then stage.appeals=stage.appeals+1 end
    local id=effects[prop.kind]
    if g.audio and g.audio:effect(id) then stage.sounds[id]=true end
  end
  return stage
end

-- Overlay 132 +0x57a0 and +0x229c. The two buttons address attachment
-- markers 14 and 15, even if only one of them holds a Prop.
local function hand(edges,tap)
  local slot=tap and View.hit(tap.x,tap.y)
  if slot then return slot end
  if edges.left then return 7 end
  if edges.right then return 8 end
end

local function busy(g,stage)
  if stage.tick<=stage.timeline.endTick+1 then return false end
  for id in pairs(stage.sounds) do
    if g.audio:effectPlaying(id) then return true end
  end
  return false
end

function Performance.update(g,dt,edges,tap)
  local stage=g.musical
  if not stage or stage.closed then return nil end
  if stage.error then return nil,stage.error end
  if g.paused then return false end
  if edges.b then return nil end
  -- The host normally supplies one fixed step. A catch-up frame must
  -- consume the press once, before the first tick's stream callbacks.
  stage.fraction=stage.fraction+dt*60
  local slot=hand(edges,tap)
  while stage.fraction>=1 and not stage:complete() do
    stage.fraction=stage.fraction-1
    local tick=stage.tick
    stage:step(slot,stage.onUse,busy(g,stage))
    slot=nil
    -- A false cue stops playback, while an absent cue leaves it alone.
    local track=stage.timeline.music[tick]
    if track~=nil then g:music(track or nil) end
  end
  return stage:complete()
end

local function restore(g,stage)
  if stage.restored then return end
  stage.restored=true
  for id in pairs(stage.sounds) do g.audio:stopEffect(id) end
  g:music(stage.track)
end

function Performance.release(g)
  local stage=g.musical
  if stage then
    stage:cancel()
    restore(g,stage)
  end
end

function Performance.play(g,state,show,title,mon,outfit)
  local total,err=Results.total(state)
  if not total then return nil,err end
  local ok,stage=pcall(prepare,g,show,mon,outfit,total)
  if not ok then return nil,missing end
  stage.title=title
  local ran,done,reason=pcall(g.playMusical,g,Performance,stage)
  restore(g,stage)
  if not ran or not done or stage.error or not stage:complete() then
    stage:cancel()
    if not ran then return nil,"The Musical could not finish." end
    return nil,stage.error or reason
  end
  local result,failure=Results.commit(state,stage)
  if not result then return nil,failure end
  state.shows[show]=math.max(state.shows[show] or 0,stage.appeals)
  return result,stage
end

return Performance
