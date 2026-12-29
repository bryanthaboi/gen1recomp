-- src/application/vs_recorder/vs_recorder_rankings.c
local Avatar = require("src.core.game4.field.Avatar")
local List = require("src.core.game4.recorder.List")
local Net = require("src.core.game4.recorder.Net")
local Records = require("src.core.game4.Records")
local Rankings = {}
local yield,floor,min,max=coroutine.yield,math.floor,math.min,math.max
local moved,records,types=1394,26,316

-- src/application/vs_recorder/vs_recorder_rankings.c:110, by what the server
-- may ask for: {the message for a record, its GAME_STAT}.
local counted={[0]=74,[25]=5,[26]=0,[27]=8,[28]=9,[29]=10,[30]=11,[31]=12,[34]=16,[39]=25,[43]=30,[44]=36,[45]=41,
  [46]=42,[47]=45,[52]=46,[57]=50,[58]=51,[66]=59,[76]=69,[77]=70}

local spots={
  {48,24,208,56,64,40,name="ranking"},
  {48,80,208,112,64,96,name="team"},
  {80,152,176,184,96,168,name="exit"},
}
-- With one screen the buttons are the two windows, and the frame has EXIT.
local single={
  {32,24,224,56,24,32,name="ranking"},
  {32,72,224,104,24,80,name="team"},
  {180,0,242,24,190,12,name="exit"},
}

local function lines(text)
  local out={}
  for line in ((text or "").."\n"):gmatch("(.-)\n") do out[#out+1]=line end
  return out
end

local function grouped(n)
  local text=("%d"):format(n)
  repeat
    local more
    text,more=text:gsub("^(%d+)(%d%d%d)","%1,%2")
  until more==0
  return text
end

local function own(p)
  local mon=p.favourite
  return {type=Avatar.type(p),species=mon and mon.species>0 and not mon.egg and mon.species or nil}
end

local function title(self,id) return self:text(types+id) end
local kinds={
  {key="types",text=0,name=title,own=function(self,team) return title(self,team.type) end},
  {key="species",text=2,name=function(self,id) return self.game.dialogue:message(237,id,nil,true) end,
    own=function(self,team) return team.species and self.game.dialogue:message(237,team.species,nil,true) or self:text(21) end},
}

local function current(self)
  local view=self.ranks
  local ranking,kind=view.list[view.ranking],kinds[view.kind]
  return ranking,kind,ranking[kind.key]
end

local function room(self) return self.ranks.last and 2 or 4 end
local function top(self,rows) return max(0,min(self.ranks.at,#rows-room(self))) end

local function info(self)
  local ranking,kind=current(self)
  local name=lines(self.game.dialogue:message(records,ranking.record,nil,true))
  local first=self.ranks.last and self:text(91) or self:text(82+kind.text)
  local mine=self:text(85+kind.text,kind.own(self,own(self.p)),self.p.name)
  return function(art)
    for i=1,min(2,#name) do art:write(name[i],32,8+16*i,15,13) end
    art:write(first,32,72,15,13)
    art:write(mine,32,88,15,13)
  end
end

-- src/application/vs_recorder/vs_recorder_screen.c:1330
local function list(self)
  return function(art)
    local ranking,kind,rows=current(self)
    local first,height=top(self,rows),self.ranks.last and 32 or 16
    local place=1
    for i,row in ipairs(rows) do
      if i>1 and row.score~=rows[i-1].score then place=i end
      local y=120+height*(i-1-first)
      if i>first and i<=first+room(self) then
        art:write(self:text(88+kind.text,("%2d"):format(place),kind.name(self,row.id)),32,y,15,13)
        if self.ranks.last then
          art:write(self.game.dialogue:message(records,95+ranking.record,{"","",grouped(row.score)},true),48,y+16,15,13)
        end
      end
    end
  end
end

local function arrows(self)
  local _,_,rows=current(self)
  local first,arrow=top(self,rows),self.art:sprite("arrow")
  if first>0 then arrow.draw(0,self.time,128,112,1) end
  if first+room(self)<#rows then
    love.graphics.push()
    love.graphics.translate(0,2*184)
    love.graphics.scale(1,-1)
    arrow.draw(0,self.time,128,184,1)
    love.graphics.pop()
  end
end

local function alone(self,g)
  local main,art=self.main,self.art
  self:paint(g,main)
  if main.shown then art:with(self.sub.tint.rows,nil,function() art:pill(180,-3,62,self:text(3)) end) end
end

local function fill(self)
  self.main.panel=33
  self.main.lines={info(self),list(self)}
  self.main.front=function() arrows(self) end
end

local function move(self,by)
  local _,_,rows=current(self)
  local at=max(0,min(#rows-room(self),top(self,rows)+by))
  if at~=top(self,rows) then self:effect(moved) end
  self.ranks.at=at
end

local function switch(self,what)
  local view=self.ranks
  self:turn({self.main},true)
  if what=="ranking" then view.ranking=view.ranking%#view.list+1
  else view.kind=view.kind%#kinds+1 end
  local _,_,rows=current(self)
  if #rows==0 then view.kind=1 end
  view.at=0
  fill(self)
  self:turn({self.main},false)
end

local function show(self,rankings)
  self.ranks={list=rankings,ranking=1,kind=1,at=0,last=self.selection=="last"}
  self.alone=alone
  fill(self)
  self:unfold(34,{{text=self:text(3),anim=0,sheet="exit",x=80,y=168}},{function(art)
    art:middle(self:text(80),56,32,144)
    art:middle(self:text(81),56,88,144)
  end})
  self.sub.front=function() List.strips(self) end
  while true do
    yield()
    local keys=self.keys
    if keys.up or keys.down then
      move(self,keys.up and -1 or 1)
      self.keys={}
    end
    local touch=keys.touch
    if touch and not self.game.dualScreen and touch[2]>=112 then
      move(self,touch[2]<152 and -room(self) or room(self))
      self.keys={}
    end
    local by=List.drag(self)
    if by~=0 then move(self,by) end
    local what=self:press(self.game.dualScreen and spots or single)
    if what=="exit" then break elseif what then switch(self,what) end
  end
  self.sub.front=nil
  self:fold()
  self.alone,self.ranks=nil,nil
end

function Rankings.run(self)
  local Menu=require("src.core.game4.recorder.Menu")
  Menu.away(self)
  local stats={}
  for record,stat in pairs(counted) do stats[tostring(record)]=Records.get(self.p,stat) end
  local all,why=Net.wait(self,self.main,279,function() return Net.rankings(self):view(own(self.p),stats) end)
  local rankings=all and all[self.selection]
  if not all then Net.trouble(self,self.main,why)
  elseif #rankings==0 then Net.tell(self,self.main,300)
  else
    -- src/application/vs_recorder/vs_recorder_rankings.c:460
    if not self.p.flags["2507"] then rankings[3]=nil end
    show(self,rankings)
  end
  Menu.home(self)
end

return Rankings
