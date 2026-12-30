-- The announcement after an event: plates come in from the last place up, then
-- the points it is worth (pokeathlon_results_announcement.c).
local Data=require("src.core.game4.pokeathlon.Data")
local Intro=require("src.core.game4.pokeathlon.Intro")
local floor=math.floor
local g=love and love.graphics
local Results={}
Results.__index=Results
local path,board="a/1/6/0","a/1/6/1"

-- places are Scores.points' list for this round; texts by team is what each
-- team reached, in words.
function Results.new(ui,course,round,places,texts)
  local self=setmetatable({ui=ui,course=course,event=course.events[round],places=places,texts=texts,plates={}},Results)
  self.art,self.score=ui:sprites(path,6,9,8,7),ui:sprites(board,0,3,2,1)
  for i=1,Data.teams do
    local entry=places[Data.teams+1-i]
    self.plates[i]={entry=entry,x=256,y=156-(i-1)*40,delay=i*10+(entry.rank==0 and 10 or 0)}
  end
  ui:dim(-1,0)
  self.thread=coroutine.create(function()
    ui:music(1139)
    ui:fade(0,6)
    ui:say(245+round)
    self.sliding=true
    ui:hold(function() return self.sliding end)
    if ui.audio and ui.audio.fanfare then ui.audio:fanfare(1209) end
    ui:wait(10)
    if places[2].rank==0 then ui:say(254) else ui:say(253,{course.teams[places[1].team].name}) end
    ui:dim(-.5,16,"bottom")
    ui:say(255)
    self.known=true
    ui:wait(16)
    ui:say(256+(round-1)*5+ui.random(0,4))
    ui.box:close()
    ui:fadeMusic(12)
    ui:fade(1,12)
  end)
  return self
end

function Results:tick()
  if not self.sliding then return end
  local moving=false
  for _,plate in ipairs(self.plates) do
    if plate.delay>0 then plate.delay,moving=plate.delay-1,true
    elseif plate.x>0 then
      if not plate.heard then plate.heard=true;self.ui:effect(2263) end
      plate.x=math.max(0,plate.x-80)
      moving=moving or plate.x>0
    end
  end
  self.sliding=moving
end

function Results:top()
  local ui=self.ui
  g.draw(ui:image(path,3,5,0),0,0)
  Intro.banner(ui,self.event,16)
  g.draw(ui:image(path,3,4,0),0,0)
  local ink=ui:palette(board,0)
  for t,team in ipairs(self.course.teams) do
    local x=(t-1)*64
    self.score:draw(0,0,x,16,{palette=t-1})
    ui:write(team.name,x+2,0,{colors=ink,bank=4})
  end
  for _,entry in ipairs(self.places) do
    local points=self.known and entry.points or 0
    for i=0,2 do self.score:draw(floor(points/10^(2-i))%10+1,0,(entry.team-1)*64+8+i*16,24) end
  end
  ui:person(Data.commentator,Data.speaking,224,112)
end

function Results:bottom()
  local ui=self.ui
  g.draw(ui:image(path,2,1,0),0,0)
  ui:message(309,303,nil,64,8,128)
  local ink=ui:palette(path,6)
  for _,plate in ipairs(self.plates) do
    if plate.x<256 then
      local x,y,entry=plate.x,plate.y+16,plate.entry
      local team=self.course.teams[entry.team]
      self.art:draw(17,0,x+128,y,{palette=entry.team+1})
      if entry.rank==0 then self.art:draw(18,ui.tick,x+48,y) end
      self.art:draw(entry.rank+5,0,x+16,y)
      ui:person(team.picture,team.npc and Data.speaking or Data.cheering,x+48,y-4)
      ui:write(team.name,x+72,y-16,{colors=ink})
      ui:write(self.texts[entry.team],x+72,y,{colors=ink})
    end
  end
end

return Results
