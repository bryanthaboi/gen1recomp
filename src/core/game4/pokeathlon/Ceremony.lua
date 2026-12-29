-- The opening and the closing of a course (pokeathlon_course_ceremony.c).
-- Above are the trainers with their points and the commentator, below all
-- twelve Pokémon in a row for each team.
local Data=require("src.core.game4.pokeathlon.Data")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Portrait=require("src.core.game4.battle.Portrait")
local Save=require("src.core.game4.pokeathlon.Save")
local floor=math.floor
local Ceremony={}
Ceremony.__index=Ceremony
local path="a/1/5/4"
local sounds={cheer=2268,loudCheer=2269,roar=2272,crowd=2274,count=2275,drum=1774}
Ceremony.music={opening=1135,victory=1142,closing=1140}

-- What the player may be introduced with: the counts in the order of the lines
-- in bank 309 from 32 on, four for each. wins are all events won together.
local stories={"joined","first","last","wins","eventLast","bonuses","instructions","failures","jumps","points","tackles",
  "falls","dashes","switches","linkJoined","linkFirst","linkLast","event0","event1","event2","event3","event4",
  "event5","event6","event7","event8","event9","selfImpedes","fans"}
local weights={8,6,3,15,6,18,3000,240,360,960,480,12,900,36,6,3,3,2,2,2,2,2,2,2,2,2,2,9,120}
local levels={11,6,3,0}
local fans={11,26,51,101,201,501,1001,2001,5001,10001,20001,50001}
local pitches={[0]=-64,-32,0,32,64,96,-32,-16,0,16,32,48,64}

function Ceremony.courseName(ui,number) return ui:text(313,number) end
function Ceremony.medalName(ui,number) return ui:text(313,15+number) end

-- The player's line and how loud the crowd gets.
function Ceremony.ownStory(ui)
  local p,values,weight=ui.player,{},{}
  local most=0
  for i,name in ipairs(stories) do
    local n=0
    if name=="wins" then for e=0,9 do n=n+Save.count(p,"event"..e) end else n=Save.count(p,name) end
    values[i],weight[i]=n,(ui.random(0,2)+floor(n/weights[i]))%256
    most=math.max(most,weight[i])
  end
  local best={}
  for i=1,#stories do if weight[i]==most then best[#best+1]=i end end
  local level=3
  for i=1,4 do if most>=levels[i] then level=4-i;break end end
  local pick=best[ui.random(#best)]
  local cheer=12
  for i,limit in ipairs(fans) do if limit>Save.count(p,"fans") then cheer=i-1;break end end
  return {bank=309,line=32+(pick-1)*4+level,value=values[pick],cheer=cheer}
end
function Ceremony.story(ui,team)
  if not team.npc then return Ceremony.ownStory(ui) end
  local sum=0
  for _,mon in ipairs(team.mons) do for i=1,5 do sum=sum+mon.stats[i]+1 end end
  return {bank=311,line=team.line,value=0,cheer=math.max(0,math.min(12,floor(sum/3)-8))}
end

-- Seventy five points less all the usual stars of a team.
function Ceremony.challenge(team)
  local n=75
  for _,mon in ipairs(team.mons) do for i=1,5 do n=n-mon.file.base[i]-1 end end
  return math.max(0,math.min(75,n))
end

-- Who gets which prize. deeds[team][member] are the counts of Save.deeds.
local efforts={[0]="jumps","tackles","failures","dashes"}
function Ceremony.awards(course,random)
  local out={challenge={},noMiss={},leaders={},effort={},lots={}}
  local function each(fn)
    for t=1,Data.teams do for m=1,Data.members do fn(course.deeds[t][m],{team=t,member=m}) end end
  end
  for t=1,Data.teams do out.challenge[t]=Ceremony.challenge(course.teams[t]) end
  local kind=random(0,3)
  for _=1,4 do
    local found=false
    each(function(d) found=found or d[efforts[kind]]>0 end)
    if found then out.kind=kind;break end
    kind=(kind+1)%4
  end
  local points,most=0,0
  each(function(d)
    points=math.max(points,d.points)
    if out.kind then most=math.max(most,d[efforts[out.kind]]) end
  end)
  each(function(d,who)
    if d.failures==0 and d.falls==0 and d.selfImpedes==0 then out.noMiss[#out.noMiss+1]=who end
    if d.points==points then out.leaders[#out.leaders+1]=who end
    if out.kind and d[efforts[out.kind]]==most then out.effort[#out.effort+1]=who end
  end)
  local at=random(0,3)
  for i=0,3 do out.lots[at+1]=i;at=(at+1)%4 end
  return out
end

-- The teams in order of their points; a tie for the first place is drawn.
function Ceremony.rank(points,lots)
  local list={}
  for t=1,#points do list[t]={team=t,points=points[t],lot=lots[t]} end
  table.sort(list,function(a,b)
    if a.points~=b.points then return a.points>b.points end
    return a.team<b.team
  end)
  local place=0
  for i,e in ipairs(list) do
    e.place=place
    if list[i+1] and list[i+1].points~=e.points then place=i end
  end
  local tied=list[1].place==list[2].place
  if tied then
    local winner,most=1,0
    for i,e in ipairs(list) do
      if e.place==0 then
        e.place=1
        if e.lot>most then winner,most=i,e.lot end
      end
    end
    list[winner].place=0
    table.insert(list,1,table.remove(list,winner))
  end
  return list,tied
end

-- ------- the two scenes

local function new(ui,course,script)
  local self=setmetatable({ui=ui,course=course,mons={},scores={},pose={},confetti={}},Ceremony)
  for t,team in ipairs(course.teams) do
    self.mons[t],self.scores[t],self.pose[t]={},{points=0,shown=0,rise=0},{at=0}
    for m,mon in ipairs(team.mons) do
      local object=Mons.new(ui,mon,t)
      object:pose("walk",0)
      object.tick=((t-1)*3+m-1)*3/2
      self.mons[t][m]=object
    end
  end
  self.people=ui:sprites(path,8,9,10,11)
  self.plates=ui:sprites(path,12,13,14,15)
  self.thread=coroutine.create(script)
  return self
end

function Ceremony:tick()
  for _,team in ipairs(self.mons) do for _,mon in ipairs(team) do mon:step() end end
  for _,score in ipairs(self.scores) do
    if score.counting then
      score.shown=math.min(Data.maxTotal,score.shown+1)
      if not self.ui:playing(sounds.count) then self.ui:effect(sounds.count) end
      if score.shown%20==0 then score.rise=score.rise+1 end
      if score.shown>=score.points then score.counting=false end
    end
  end
  for _,pose in ipairs(self.pose) do pose.at=pose.at+1 end
  self:snow()
end

-- Paper falls through the upper screen, then once through the lower one.
function Ceremony:snow()
  local random=self.ui.random
  if self.snowing then
    self.since=(self.since or 0)+1
    if self.since>(self.delay or 4) then
      for _=1,random(2,3) do
        if #self.confetti<64 then
          self.confetti[#self.confetti+1]={x=random(0,255),y=0,fall=1.5+random(0,4)/2,sway=.05+random(0,1)/2,
            speed=random(1,5),angle=0,seq=random(0,1),born=self.ui.tick}
        end
      end
      self.delay,self.since=random(4,11),0
    end
  end
  for i=#self.confetti,1,-1 do
    local bit=self.confetti[i]
    bit.x=bit.x+math.sin(math.rad(bit.angle*bit.speed))*bit.sway
    bit.y=bit.y+bit.fall
    if bit.y>224 then
      if bit.below then table.remove(self.confetti,i) else bit.below,bit.y=true,0 end
    end
    bit.angle=bit.angle+random(0,1)
  end
end

function Ceremony:cheer(team,on)
  self.pose[team]={cheering=on,at=0}
end
function Ceremony:add(team,points)
  local score=self.scores[team]
  if points>0 then score.points,score.counting=math.min(Data.maxTotal,score.points+points),true end
end
function Ceremony:counting()
  for _,score in ipairs(self.scores) do if score.counting then return true end end
  return false
end

local function opening(self)
  local ui=self.ui
  ui:fade(0,6,"top")
  ui:say(0,{Ceremony.courseName(ui,self.course.number)})
  ui:dim(1,0)
  ui:effect(sounds.cheer)
  ui:wait(6)
  ui:fade(0,24)
  for t,team in ipairs(self.course.teams) do
    local story=self.stories[t]
    ui:say(story.line,{team.name,tostring(story.value)},story.bank)
    self:cheer(t,true)
    ui:effect(story.cheer<5 and sounds.cheer or sounds.loudCheer,pitches[story.cheer])
    for _,mon in ipairs(self.mons[t]) do mon:pose("jump",1,true) end
    local names={team.name}
    for i,mon in ipairs(team.mons) do names[i+1]=mon.nickname end
    ui.box:message(309,1,names)
    ui:wait(31)
    for m,mon in ipairs(self.mons[t]) do mon:pose("walk",0);mon.tick=(m-1)*3/2 end
    self:cheer(t,false)
    ui:hold(function() return ui.box:busy() end)
  end
  ui:say(2)
  ui.box:close()
  ui:fadeMusic(90)
  ui:effect(sounds.loudCheer)
  ui:fade(1,90)
end

function Ceremony.opening(ui,course)
  local self=new(ui,course,opening)
  self.stories={}
  for t,team in ipairs(course.teams) do self.stories[t]=Ceremony.story(ui,team) end
  ui.light.top,ui.light.bottom=-1,0
  return self
end

-- One Pokémon after another cries and jumps while its team's points rise.
local function award(self,list,number,points)
  local ui=self.ui
  for _,who in ipairs(list) do
    local team=self.course.teams[who.team]
    local mon,object=team.mons[who.member],self.mons[who.team][who.member]
    self.course.awards[who.team]=(self.course.awards[who.team] or 0)+1
    self:add(who.team,points)
    ui:cry(mon)
    ui.box:message(309,number,{team.name,mon.nickname})
    object:pose("jump",1,true)
    ui:wait(62)
    ui:hold(function() return not object:over() or ui:crying() end)
    object:pose("walk",0)
    ui:hold(function() return ui.box:busy() end)
  end
end

local function closing(self)
  local ui,course=self.ui,self.course
  local prizes=self.prizes
  course.awards={}
  ui:fade(0,6)
  ui:say(3);ui:say(4)
  for t=1,Data.teams do self:add(t,prizes.challenge[t]) end
  for t,team in ipairs(course.teams) do ui:say(5,{team.name,tostring(prizes.challenge[t])}) end
  ui:say(6)
  if #prizes.noMiss>0 then
    ui:say(7);award(self,prizes.noMiss,8,10);ui:say(10)
  else ui:say(9) end
  ui:say(11);award(self,prizes.leaders,12,20);ui:say(10)
  if prizes.kind then
    ui:say(14);ui:say(15+prizes.kind);award(self,prizes.effort,20,10);ui:say(21)
  end
  ui:stopMusic()
  ui:effect(sounds.drum)
  ui:say(22)
  local function counted()
    ui:hold(function() return self:counting() end)
    ui:wait(31)
  end
  for round=1,Data.rounds do
    counted()
    for t=1,Data.teams do self:add(t,course.rounds[round].points[t]) end
    ui:say(23,{tostring(round)})
  end
  counted()
  local points={}
  for t=1,Data.teams do points[t]=self.scores[t].points end
  local order,tied=Ceremony.rank(points,prizes.lots)
  if tied then ui:say(24) end
  local winner=order[1].team
  course.totals,course.order=points,order
  ui:say(25,{tostring(points[winner])})
  self.winner=winner
  self.snowing=true
  self:cheer(winner,true)
  ui:stopEffect(sounds.drum)
  ui:effect(sounds.crowd);ui:effect(sounds.roar)
  ui:music(Ceremony.music.victory)
  local name=course.teams[winner].name
  ui:say(26,{name})
  self.medal=true
  ui:say(27,{name,Ceremony.medalName(ui,course.number)})
  if course.teams[winner].npc then ui:say(30,{Ceremony.courseName(ui,course.number)})
  else
    local record=Save.course(ui.player,course.number)
    if (record and record.total or 0)<points[winner] then
      ui:say(29,{name,Ceremony.courseName(ui,course.number)})
    end
  end
  ui:stopEffect(sounds.crowd)
  ui:say(31)
  ui.box:close()
  ui:fadeMusic(30)
  ui:fade(1,30)
end

-- Leaves course.totals, course.order and course.awards behind.
function Ceremony.closing(ui,course)
  local self=new(ui,course,closing)
  self.prizes=Ceremony.awards(course,ui.random)
  ui:dim(-1,0)
  return self
end

-- ------- drawing

local g=love and love.graphics
function Ceremony:top()
  local ui=self.ui
  g.draw(ui:image(path,1,4,0),0,0)
  for _,bit in ipairs(self.confetti) do
    if not bit.below then self.plates:draw(11+bit.seq,ui.tick-bit.born,bit.x,bit.y) end
  end
  ui:person(Data.commentator,Data.speaking,128,112)
  for t,team in ipairs(self.course.teams) do
    local x,score,pose=(t-1)*64+32,self.scores[t],self.pose[t]
    self.plates:draw(0,0,x,72-score.rise,{palette=t})
    for i=0,2 do
      self.plates:draw(floor(score.shown/10^(2-i))%10+1,0,x-16+i*16,72-score.rise)
    end
    local up=0
    if pose.cheering then
      local jump=self.people:pose(1,pose.at)
      up=jump and jump.translate_y or 0
    end
    ui:person(team.picture,pose.cheering and (team.npc and Data.speaking or Data.cheering) or Data.standing,x,136+up)
  end
end

function Ceremony:bottom()
  local ui=self.ui
  g.draw(ui:image(path,3,6,0),0,0)
  for t,team in ipairs(self.mons) do
    for m,mon in ipairs(team) do
      if not self.winner or m==1 then mon:draw(32+64*(t-1),48*m,{shadow=false}) end
    end
  end
  if self.winner then
    g.draw(ui:image(path,3,7,0),0,0)
    for i,mon in ipairs(self.course.teams[self.winner].mons) do
      local picture=Portrait.get(ui.cart,Portrait.of(mon),false,1,mon.gender==1,mon.shiny)
      g.draw(picture,48+(i-1)*80-40,112-40)
    end
  end
  if self.medal then
    local n=self.course.number
    ui:sprites(path,n+23,n+28,33,34):draw(0,ui.tick,128,56)
  end
  local paper=ui:sprites(path,12,16,17,18)
  for _,bit in ipairs(self.confetti) do
    if bit.below then paper:draw(bit.seq,ui.tick-bit.born,bit.x,bit.y) end
  end
end

return Ceremony
