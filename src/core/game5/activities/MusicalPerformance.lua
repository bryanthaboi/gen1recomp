-- One offline performance. Keep the cast and all pending inputs outside
-- the save. Only the completed judging result belongs to this trainer.
local Judging=require("src.core.game5.activities.MusicalJudging")
local Results=require("src.core.game5.activities.MusicalResults")
local View=require("src.core.game5.activities.MusicalView")
local Scene=require("src.core.game5.activities.MusicalScene")
local Stage=require("src.core.game5.activities.MusicalStage")
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game5.battle.Data")
local bit=require("bit")
local Records=require("src.core.game5.activities.MusicalRecords")
local Performance={}
local missing="Missing or damaged Musical data. Please re-import Black."
local effects={[0]=0x631,0x632,0x633,0x5e6,0x634}

local function roll(n) return math.random(n)-1 end

-- Personal data keeps Diglett and Dugtrio on the ground and stops
-- species with one-way sprites from turning over (+0x0a and +0x21).
local function trait(cart,id,form)
  local row=Binary.reader(cart:member("a/0/1/6",id))
  form=Data.formIndex(id,form)
  if form>0 and form<row.u8(32) and row.u16(28)>0 then
    row=Binary.reader(cart:member("a/0/1/6",row.u16(28)+form-1))
  end
  return {grounded=bit.band(row.u16(10),0x1000)~=0,oneWay=bit.band(row.u8(33),0x40)~=0}
end

local function prepare(g,show,mon,outfit,total)
  local archive=g.cart:archive("a/1/1/"..show)
  local program,stream=archive.member(0),archive.member(2)
  assert(program:byte(7)==show-1)
  local rows=g.cart:archive("a/0/4/5").member(101)
  local stage=assert(Judging.new(program,stream,rows,outfit,total,roll))
  stage.actors[stage.player].species=mon.id
  stage.names,stage.trainers,stage.program={},{},program
  local traits={}
  for i=0,3 do
    traits[i]=trait(g.cart,stage.actors[i].species,i==stage.player and mon.form or 0)
    local own,text,entrant=i==stage.player,g.battle.data.text,stage.actors[i].entrant
    stage.names[i]=own and g.battle:label(mon) or text:get(77,entrant)
    if not own then stage.trainers[i]=text:get(76,entrant) end
  end
  stage.show,stage.mon,stage.outfit=show,mon,outfit
  stage.appeals,stage.fraction,stage.sounds=0,0,{}
  stage.lead=View.lead
  stage.traits=traits
  stage.onUse=function(index,slot,prop)
    stage.moving:use(index,slot,prop)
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

local function appealing(stage)
  local prop=stage.window and stage.window.prop
  for i=0,3 do
    for _,worn in pairs(stage.actors[i].props) do
      if worn==prop then return i end
    end
  end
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
  while stage.fraction>=1 and stage.lead>0 do
    stage.fraction,stage.lead,slot=stage.fraction-1,stage.lead-1,nil
  end
  while stage.fraction>=1 and not stage:complete() do
    stage.fraction=stage.fraction-1
    local tick=stage.tick
    stage:step(slot,stage.onUse,busy(g,stage))
    slot=nil
    stage.moving:step(appealing(stage))
    if #stage.moving.bursts>0 and g.audio:effect(0x7a9) then stage.sounds[0x7a9]=true end
    stage.scene:step(stage.moving)
    -- A false cue stops playback, while an absent cue leaves it alone.
    local track=stage.timeline.music[tick]
    if track~=nil then g:music(track or nil) end
  end
  return stage:complete()
end

local function restore(g,stage)
  if stage.restored then return end
  stage.restored=true
  stage.scene:release()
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

Performance.trait=trait

-- The cast is chosen before the player opens the Prop Case.
function Performance.new(g,state,show,title,mon,outfit)
  local total,err=Results.total(state)
  if not total then return nil,err end
  local ok,stage=pcall(prepare,g,show,mon,outfit,total)
  if not ok then return nil,missing end
  stage.title=title
  return stage
end

function Performance.play(g,state,stage)
  stage:dress(g.cart:archive("a/0/4/5").member(101),stage.outfit)
  local ready,scene,moving=pcall(function()
    return Scene.new(g.cart,stage.program:byte(1)),
      Stage.new(stage.timeline,function(i) return g.cart:member(Stage.archive,i) end,stage.actors,stage.player,stage.traits)
  end)
  if not ready then return nil,missing end
  stage.scene,stage.moving,stage.track=scene,moving,g.track
  local ran,done,reason=pcall(g.playMusical,g,Performance,stage)
  restore(g,stage)
  if not ran or not done or stage.error or not stage:complete() then
    stage:cancel()
    if not ran then return nil,"The Musical could not finish." end
    return nil,stage.error or reason
  end
  local result,failure=Results.commit(state,stage)
  if not result then return nil,failure end
  Records.finish(state,stage,result,stage.program,roll)
  state.shows[stage.show]=math.max(state.shows[stage.show] or 0,stage.appeals)
  return result
end

return Performance
