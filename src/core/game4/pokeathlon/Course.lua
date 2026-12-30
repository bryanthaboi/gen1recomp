-- One whole course: three Pokémon are chosen, the teams are introduced, three
-- events follow with an announcement after each, then the awards. Everything
-- won is saved at the end (pokeathlon_course.c, pokeathlon_save.c).
--
--   Course.open(game,{number=0,supreme=false},done)
-- done gets {cancelled=true} or {total=,points=,rank=}: athlete points before
-- and after the limit of a total, and the place from 0.
local Box=require("src.core.game4.pokeathlon.Box")
local Ceremony=require("src.core.game4.pokeathlon.Ceremony")
local Data=require("src.core.game4.pokeathlon.Data")
local Events=require("src.core.game4.pokeathlon.Events")
local Intro=require("src.core.game4.pokeathlon.Intro")
local Results=require("src.core.game4.pokeathlon.Results")
local Save=require("src.core.game4.pokeathlon.Save")
local Scores=require("src.core.game4.pokeathlon.Scores")
local Teams=require("src.core.game4.pokeathlon.Teams")
local Ui=require("src.core.game4.pokeathlon.Ui")
local Course={}

function Course.ready(cart,number) return Events.ready(Data.course(cart,number)) end

-- What an Aprijuice left the Pokémon at a place in the party, five numbers in
-- the Summary's order, or nil.
function Course.juice(player,slot)
  local ok,module=pcall(require,"src.core.game4.Aprijuice")
  return ok and module.effect and module.effect(player,slot) or nil
end

-- What the scenes share. deeds[team][member] counts what each Pokémon does,
-- see Save.deeds, and instructions what the player told them.
function Course.state(number,events,teams,supreme)
  local course={number=number,events=events,teams=teams,supreme=supreme,rounds={},deeds={},instructions=0,awards={}}
  for t=1,Data.teams do
    course.deeds[t]={}
    for m=1,Data.members do
      course.deeds[t][m]={}
      for _,name in ipairs(Save.deeds) do course.deeds[t][m][name]=0 end
    end
  end
  return course
end
-- Counts something a Pokémon did, up to 9999.
function Course.count(course,team,member,name,n)
  local deeds=course.deeds[team][member]
  deeds[name]=math.min(9999,deeds[name]+(n or 1))
end

-- scores[team] in, a round of the course out.
function Course.finish(cart,course,round,scores)
  local event=course.events[round]
  local places=Scores.points(cart,event,Scores.rank(scores,Data.lowest(event)))
  local out={event=event,places=places,scores=scores,points={}}
  for _,entry in ipairs(places) do
    out.points[entry.team]=entry.points
    if entry.team==1 then out.won=entry.rank==0;out.last=entry.rank~=0 and entry.rank==places[#places].rank end
  end
  course.rounds[round]=out
  return out
end

local function kept(mon)
  return {species=mon.species,form=mon.form,gender=mon.gender,shiny=mon.shiny,pid=mon.pid}
end
local function flag(p,n) p.flags=p.flags or {};p.flags[tostring(n)]=true end

-- Writes a finished course into the save. Returns what the script is told.
function Course.save(game,course)
  local p,cart,number=game.player,game.cart,course.number
  local mine=course.teams[1].mons
  local total,least,rank=course.totals[1],math.huge,3
  for t=1,Data.teams do least=math.min(least,course.totals[t]) end
  for _,entry in ipairs(course.order) do if entry.team==1 then rank=entry.place end end
  local won=rank==0
  if won then
    for _,mon in ipairs(mine) do
      Save.addMedal(p,mon.species,number)
      if Save.medals(p,mon.species)==31 then flag(p,0xF0) end
    end
  end
  Save.addPoints(p,total)
  for _,round in ipairs(course.rounds) do
    if Save.beats(round.event,Save.record(p,round.event),round.scores[1]) then
      Save.setBest(p,round.event,round.points[1])
    end
  end
  local old=Save.course(p,number)
  if won and (not old or total>old.total) then
    local record={total=math.min(Data.maxTotal,total),scores={},mons={}}
    for i,round in ipairs(course.rounds) do record.scores[i]=round.points[1] end
    for i,mon in ipairs(mine) do record.mons[i]=kept(mon) end
    Save.setCourse(p,number,record)
  end
  local all=true
  for i=0,4 do
    local record=Save.course(p,i)
    all=all and record~=nil and record.total~=0
  end
  if all then flag(p,0xEF) end
  local packed={}
  for i,mon in ipairs(mine) do packed[i]=Save.packed(mon) end
  for _,round in ipairs(course.rounds) do Save.addResult(p,round.event,round.scores[1],packed) end
  Save.add(p,"joined",1)
  if won then Save.add(p,"first",1);Save.setStatues(p,mine)
  elseif total==least then Save.add(p,"last",1) end
  for _,round in ipairs(course.rounds) do
    if round.won then Save.add(p,"event"..round.event,1) elseif round.last then Save.add(p,"eventLast",1) end
  end
  Save.add(p,"bonuses",course.awards[1] or 0)
  Save.add(p,"instructions",course.instructions)
  for _,deeds in ipairs(course.deeds[1]) do for name,n in pairs(deeds) do Save.add(p,name,n) end end
  Save.add(p,"playTime",math.floor((course.ticks or 0)/1800))
  all=true
  for event=0,9 do
    local record=Save.record(p,event)
    all=all and record~=nil and Save.beats(event,Data.target(cart,event),record)
  end
  if all then flag(p,0xF1) end
  return {total=total,points=total,rank=rank}
end

-- Everything between the opening and the end of the awards.
function Course.play(ui,course)
  local cart=ui.cart
  local began=ui.tick
  ui:music(Ceremony.music.opening)
  ui:run(Ceremony.opening(ui,course))
  for round=1,#course.events do
    local number=course.events[round]
    local event=Events.get(number)
    course.round=round
    ui.eventMusic=round==#course.events and 1138 or 1137
    ui:run(Intro.new(ui,number,round))
    ui:stopMusic()
    local scores=ui:run(event.new(ui,course))
    local out=Course.finish(cart,course,round,scores)
    local texts={}
    for t=1,Data.teams do texts[t]=event.words(ui,scores[t]) end
    ui:run(Results.new(ui,course,round,out.places,texts))
  end
  ui:music(Ceremony.music.closing)
  ui:run(Ceremony.closing(ui,course))
  course.ticks=ui.tick-began
end

function Course.open(game,options,done)
  local cart,number=game.cart,options.number
  if not Course.ready(cart,number) then return done({cancelled=true}) end
  return Ui.open(game,function(ui)
    local p=game.player
    local chosen=ui:run(Box.new(ui,number,options.supreme,function(slot) return Course.juice(p,slot) end))
    if not chosen then return {cancelled=true} end
    local mons={}
    for i,pick in ipairs(chosen) do mons[i]=Teams.mon(game,pick.mon,pick.slot and Course.juice(p,pick.slot)) end
    local teams={Teams.player(game,mons)}
    for i,npc in ipairs(Teams.choose(number,options.supreme,ui.random)) do teams[i+1]=Teams.npc(game,npc) end
    local course=Course.state(number,Data.course(cart,number),teams,options.supreme)
    Course.play(ui,course)
    return Course.save(game,course)
  end,done)
end

return Course
