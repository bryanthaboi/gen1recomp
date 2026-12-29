-- The friends of one Musical: how they meet, and what their games tell each
-- other until the show is over.
local Friends=require("src.online.global.Friends")
local Link=require("src.core.game5.global.Link")
local Outfit=require("src.core.game5.activities.Outfit")
local Results=require("src.core.game5.activities.MusicalResults")
local Services=require("src.core.game5.menu.Services")
local Shows=require("src.online.global.Shows")
local Strings=require("src.core.Strings")
local Wait=require("src.core.game5.global.Wait")
local Company={}
Company.__index=Company
local club,terminal=209,208
local tries,refresh=8,3
local alone=Strings.source("You need friends in your Pal Pad to perform together.")
local closed=Strings.source("Musicals with friends are not available right now.")
local gathering=Strings.source("Waiting for friends")
local looking=Strings.source("Looking for a group")
local leading=Strings.source("Friends can join now. Start when everyone is here.")
local following=Strings.source("The leader starts the show when everyone is here.")
local dressing=Strings.source("Waiting until everyone is dressed up.")
local ending=Strings.source("Waiting for the other games.")
local start=Strings.source("Start")
local left=Strings.source("The group has broken up.")

local function trouble(g,why)
  if why=="gone" or why=="full" then return g:say(Strings.get(left)) end
  g:say((g.text:get(terminal,why=="rate_limited" and 40 or 171):gsub("{.-}","")))
end

-- ------- what the games tell each other

function Company.new(shows,group)
  return setmetatable({shows=shows,group=group,taken={}},Company)
end

local function own(self) return self.group.members[self.group.seat+1] end

local function turn(self)
  local shows,group=self.shows,self.group
  if group.stage=="open" and self.begin then
    self.begin=nil
    return shows:start(group.group)
  elseif group.stage=="dress" and self.outfit and not own(self).ready then return shows:dress(group.group,self.outfit)
  elseif group.stage=="play" and self.appeals and not self.told then
    local over=self.over
    local got,why=shows:play(group.group,group.rev,self.appeals,over)
    if got~=nil and over then self.told=true end
    return got,why
  end
  return shows:wait(group.group,group.rev)
end

local function work(self)
  local failed=0
  while self.group.stage~="done" and self.group.stage~="closed" do
    local got,why=turn(self)
    if got then self.group=got end
    if got~=nil then failed=0
    elseif why=="alone" then failed=0
    else
      failed=failed+1
      if why~="offline" and why~="rate_limited" or failed>tries then
        self.lost=why
        return
      end
      self.shows:pause(2)
    end
    coroutine.yield()
  end
end

-- Once a frame, whatever is on the screen.
function Company:beat()
  if self.closed then return end
  self.job=self.job or Link.job(function() return work(self) end)
  if self.job() then self.closed=true end
end

function Company:leave()
  self.shows.terminal:cancel()
  self.closed=true
  if self.group.stage~="done" and self.group.stage~="closed" and not self.lost then
    local job=Link.job(function() return self.shows:leave() end)
    self.beat=function() if job and job() then job=nil end end
    return job
  end
end

local function wait(self,g,line,over)
  Wait.run(g,Strings.get(gathering),Strings.get(line),function()
    while not over() and not self.closed do coroutine.yield() end
  end)
end

-- ------- the show

-- Every game draws the same numbers from the seed.
function Company:dice()
  local state=self.group.seed
  return function(n)
    state=state*16807%2147483647
    return math.floor(state/2147483647*n)
  end
end

local function wardrobe(g,member)
  local all={}
  for id=0,99 do all[#all+1]=id end
  local mon=member.mon
  local outfit=Outfit.new(g.cart,mon,all)
  if not outfit then
    mon.form=0
    outfit=assert(Outfit.new(g.cart,mon,all))
  end
  return outfit
end

function Company:setup(g)
  self.g,self.people,self.seat,self.points=g,#self.group.members,self.group.seat,self.group.points
  for i,member in ipairs(self.group.members) do if i-1~=self.seat then wardrobe(g,member) end end
end

local function each(self,stage,visit)
  for i=0,3 do
    local seat=stage.actors[i].person
    if seat and seat~=self.seat then visit(i,self.group.members[seat+1],stage.actors[i]) end
  end
end

-- Overlay 10 +0x188c has the models of friends.
function Company:cast(stage)
  each(self,stage,function(i,member,actor)
    actor.mon,actor.species=member.mon,member.mon.id
    actor.model,stage.trainers[i]=member.gender==1 and 4 or 1,member.name
  end)
end

function Company:outfits(stage)
  local out={}
  each(self,stage,function(i,member)
    local outfit=wardrobe(self.g,member)
    outfit.angles={}
    for _,one in ipairs(member.outfit) do
      if Outfit.place(outfit,one[2],one[1]+7) then outfit.angles[one[1]+7]=one[3] end
    end
    out[i]=outfit
  end)
  return out
end

-- Answers whether the show goes on.
function Company:dressed(g,outfit)
  self.outfit={}
  for marker,id in pairs(outfit.placed) do table.insert(self.outfit,{marker-7,id,outfit.angles and outfit.angles[marker] or 0}) end
  wait(self,g,dressing,function() return self.group.stage~="dress" end)
  self.appeals={}
  return self.group.stage=="play" or self.group.stage=="done"
end

function Company:follow(stage)
  if #self.appeals<#stage.made then
    self.appeals={}
    for i,one in ipairs(stage.made) do self.appeals[i]=one end
  end
  each(self,stage,function(i,member)
    for n=(self.taken[i] or 0)+1,#member.appeals do
      stage:call(i,member.appeals[n][1],member.appeals[n][2])
      self.taken[i]=n
    end
  end)
end

function Company:ended(g,stage)
  self:follow(stage)
  self.over=true
  wait(self,g,ending,function() return self.group.stage~="play" end)
end

function Company:recall(show,made)
  each(self,show,function(i,member)
    for _,one in ipairs(member.appeals) do show:call(i,one[1],one[2]) end
  end)
  for _,one in ipairs(made) do show:call(show.player,one[1],one[2]) end
end

function Company:trouble(g)
  if self.group.stage=="closed" then return Strings.get(left) end
  return (g.text:get(terminal,171):gsub("{.-}",""))
end

-- ------- the group

local Room={}
function Room.press(g,key)
  local s=g.service
  if key=="b" then return g:resume() end
  if key=="up" then s.index=math.max(1,s.index-1)
  elseif key=="down" then s.index=math.min(math.max(1,#s.rows()),s.index+1)
  elseif (key=="a" or key=="start") and s.ready() then return g:resume(s.index) end
end
function Room.tap(g,x,y)
  local s=g.service
  if y>=168 then
    if x>=184 then return g:press("b") end
    if s.button and x<88 then return g:press("a") end
  elseif s.pick and y>=48 then
    local i=math.floor((y-48)/24)+1
    if s.rows()[i] then
      s.index=i
      return g:press("a")
    end
  end
end
function Room.update(g)
  local s=g.service
  if s.follow and s.follow() then return g:resume("over") end
end
function Room.release() end
function Room.draw(g)
  local ui,s=g.options,g.service
  local rows=s.rows()
  ui:drawHeader(s.title)
  g.small:draw(s.line,8,28,ui.ink[0])
  for i,text in ipairs(rows) do
    local y,active=24+24*i,s.pick and s.index==i
    ui:drawBar(y,active,1,math.floor(g.time*60))
    g.font:draw(text,8,y+4,ui.ink[active and 7 or 0])
  end
  if s.button and s.ready() then ui.buttons:draw(s.button,0,168,88,true) end
  ui.buttons:draw(g.text:get(9,66),184,168,72,false,true)
end

local function title(g,show) return require("src.core.game5.activities.Musical").title(g,show) end

-- Answers whether the show may begin.
local function gather(g,company)
  local leader=company.group.seat==0
  g.company=company
  local answer
  repeat
    answer=Services.open(g,Room,{title=title(g,company.group.show),index=1,
      line=Strings.get(leader and leading or following),button=leader and Strings.get(start) or nil,
      rows=function()
        local out={}
        for i,one in ipairs(company.group.members) do out[i]=("%s   %s"):format(one.name,g.battle:name(one.mon.id)) end
        return out
      end,
      ready=function() return leader and #company.group.members>1 end,
      follow=function() return company.closed or company.group.stage~="open" end})
    if type(answer)=="number" then company.begin=true end
  until type(answer)~="number"
  if company.group.stage=="dress" then
    company:setup(g)
    return true
  end
  local over=answer=="over"
  company:leave()
  g.company=nil
  if over then trouble(g,company.group.stage=="closed" and "gone" or company.lost) end
end

local function groups(g,shows,known)
  local found,since,job={},-1/0,nil
  local at=Services.open(g,Room,{title=Strings.get(looking),index=1,line="",pick=true,
    rows=function()
      local out={}
      for i,one in ipairs(found) do out[i]=("%s   %s   %d/%d"):format(one.name,title(g,one.show),one.size,Shows.SEATS) end
      return out
    end,
    ready=function() return found[1]~=nil end,
    follow=function()
      if job then
        local over,list=job()
        if over then
          job,since=nil,g.time
          if list then found=list end
          g.service.index=math.max(1,math.min(#found,g.service.index))
          g.service.line=found[1] and "" or Strings.get(gathering)
        end
      elseif g.time-since>=refresh then job=Link.job(function() return (shows:find(known)) end) end
    end})
  shows.terminal:cancel()
  return at and found[at]
end

-- ask has the questions of the receptionist. Answers the company once it is
-- complete, or nil when the player goes back.
function Company.meet(g,state,mon,ask)
  local port=Link.terminal(g)
  local shows,friends=Shows.new(port,5,g),Friends.new(port,5,g)
  local function busy(run) return Wait.run(g,Strings.get(looking),(g.text:get(club,8):gsub("{.-}","")),run) end
  local features=busy(function() return port:features() end)
  if not features then return trouble(g,"offline") end
  if not features.shows then return g:say(Strings.get(closed)) end
  local list,why=busy(function() return friends:list() end)
  if not list then return trouble(g,why) end
  local known={}
  for _,one in ipairs(list) do if one.pair then known[#known+1]=one.pair end end
  if #known==0 then return g:say(Strings.get(alone)) end
  while true do
    local role,group,reason=ask.role(),nil,nil
    if not role then return end
    if role==1 then
      local show=ask.show()
      if show then
        group,reason=busy(function() return shows:lead(known,mon,show,(Results.total(state))) end)
      end
    else
      local one=groups(g,shows,known)
      if one then group,reason=busy(function() return shows:join(one.group,known,mon) end) end
    end
    if group then
      local company=Company.new(shows,group)
      if gather(g,company) then return company end
    elseif reason then trouble(g,reason) end
  end
end

return Company
