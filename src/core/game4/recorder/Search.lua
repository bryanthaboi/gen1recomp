-- src/application/vs_recorder/vs_recorder_video_search.c
local Choose = require("src.core.game4.gts.Choose")
local List = require("src.core.game4.recorder.List")
local Net = require("src.core.game4.recorder.Net")
local Page = require("src.core.game4.frontier.Page")
local Search = {}
local yield,floor,min,max=coroutine.yield,math.floor,math.min,math.max
local moved,refused=1394,1404
local names=237

-- src/application/vs_recorder/vs_recorder_video_search.c:446
local places={}
for i,types in ipairs({{0},{1,2,3,4,5,6},{7},{8,9,10,11,12,13}}) do places[i]={text=168+i,label=164+i,types=types} end
for type=14,32 do places[#places+1]={text=159+type,label=132+type,types={type}} end
local colosseum=List.kinds.colosseum.query.types

local lower={first=1,
  {40,16,216,48,56,32,name="place"},
  {40,56,216,88,56,72,name="species"},
  {128,152,224,184,144,168,name="ok"},
  {32,152,128,184,48,168,name="exit"},
}
local upper={first=1,
  {16,18,240,68,24,30,name="place"},
  {16,70,240,102,24,80,name="species"},
  lower[3],lower[4],
}

-- Without the search by location and its part of both panels (docs/heartgold.md).
local function without(self,g,engine,from,to,plain)
  local quads=self.quads or {}
  self.quads=quads
  if not quads[engine] then
    quads[engine]={g.newQuad(0,0,256,from,256,192),g.newQuad(0,to,256,192-to,256,192),g.newQuad(0,plain,256,4,256,192)}
  end
  local q=quads[engine]
  self:panel(g,engine,q[1],0,0)
  self:panel(g,engine,q[2],0,to)
  for y=from,to-4,4 do self:panel(g,engine,q[3],0,y) end
end

local function species(self,id) return self.game.dialogue:message(names,id,nil,true) end

local function describe(self,wanted)
  self.main.lines={function(art)
    art:write(self:text(48),32,24,15,13)
    art:write(self:text(49),32,72,15,13)
    art:write(wanted.place and self:text(wanted.place.label) or self:text(125),40,40,15,13)
    art:write(wanted.species and species(self,wanted.species) or self:text(125),40,88,15,13)
  end}
end

local function exit(self) return {text=self:text(3),anim=0,sheet="exit",x=80,y=168} end
local function both(self)
  return {{text=self:text(3),anim=0,sheet="exit",x=32,y=168},{text=self:text(111),anim=1,sheet="exit",x=128,y=168}}
end

local function swap(self,out)
  repeat
    local done=self:glaze(self.sub,out)
    yield()
  until done
end

local function only(self,g) self:paint(g,self.sub) end

-- A list on the touch screen, so many rows of it at a time. Answers one of it.
local function choose(self,entries,opts)
  local sub=self.sub
  local at,first,picked=1,0,nil
  local last=max(0,#entries-opts.rows)
  sub.panel,sub.buttons=opts.panel,{exit(self)}
  sub.lines={function(art)
    for i=1,min(opts.rows,#entries) do art:write(entries[first+i].text,opts.x,24+opts.height*(i-1),15,13) end
  end}
  sub.front=function(g)
    if last>0 then List.strips(self) end
    local arrow=self.art:sprite("arrow")
    if first>0 then arrow.draw(0,self.time,128,24,1) end
    if first<last then
      g.push()
      g.translate(0,240)
      g.scale(1,-1)
      arrow.draw(0,self.time,128,120,1)
      g.pop()
    end
  end
  swap(self,false)
  sub.shown=true
  local function point() sub.cursor:show(opts.x-8,24+opts.height*(at-first-1)+floor(opts.height/2)) end
  local function scroll(by)
    local to=max(0,min(last,first+by))
    if to~=first then
      first=to
      self:effect(moved)
    end
  end
  if self.keyed then point() end
  repeat
    yield()
    local keys,touch=self.keys,self.keys.touch
    if touch then
      self.keyed=nil
      sub.cursor:hide()
      if Page.within(touch,80,152,176,184) then
        self:confirm(touch[1],touch[2])
        picked=0
      elseif not self.game.dualScreen and last>0 and Page.within(touch,8,0,opts.left-1,136) then
        scroll(touch[2]<72 and -opts.rows or opts.rows)
      elseif not self.game.dualScreen and last>0 and Page.within(touch,opts.right+1,0,248,136) then
        scroll(touch[2]<72 and -opts.rows or opts.rows)
      else
        for i=1,min(opts.rows,#entries) do
          if Page.within(touch,opts.left,24+opts.height*(i-1),opts.right,23+opts.height*i) then
            self:confirm(touch[1],touch[2])
            picked=first+i
          end
        end
      end
    elseif keys.up or keys.down or keys.left or keys.right then
      local step=(keys.up or keys.down) and 1 or opts.rows
      if self.keyed then at=max(1,min(#entries,at+((keys.up or keys.left) and -step or step))) else at=first+1 end
      self.keyed=true
      first=max(at-opts.rows,min(first,at-1))
      self:effect(moved)
      point()
    elseif keys.a then
      self:confirm()
      if self.keyed then picked=at end
      self.keyed=true
      point()
    elseif keys.b then self:confirm() picked=0 end
    local by=List.drag(self)
    if by~=0 then scroll(by) end
  until picked
  if self.keyed then sub.cursor:hide() end
  sub.shown,sub.front=false,nil
  yield()
  swap(self,true)
  sub.buttons,sub.panel,sub.lines=nil,nil,{}
  return entries[picked]
end

local function wherever(self)
  local list={}
  for i=1,self.p.flags["2507"] and #places or 5 do list[i]={text=self:text(places[i].text),place=places[i]} end
  local got=choose(self,list,{panel=61,rows=3,height=32,x=56,left=48,right=208})
  return got and got.place
end

-- asm/vs_recorder_data.s:433
local function letters(self)
  local sub,spots,seen=self.sub,{},{}
  for i=1,9 do
    local x,y=40+72*((i-1)%3),24+32*floor((i-1)/3)
    spots[i]={x,y,x+32,y+24,x+16,y+12,name=i}
    seen[i]={}
    for letter=3*(i-1),min(25,3*i-1) do
      for _,id in ipairs(Choose.ofLetter(self,letter)) do seen[i][#seen[i]+1]={text=species(self,id),species=id} end
    end
  end
  spots[10]={80,152,176,184,96,168,name="exit"}
  while true do
    sub.panel,sub.buttons=60,{exit(self)}
    sub.lines={function(art)
      for i=1,9 do
        local lit=#seen[i]>0
        art:middle(self:text(67+i),spots[i][1],spots[i][2]+4,32,lit and 15 or 12,lit and 13 or 11)
      end
    end}
    swap(self,false)
    sub.shown,self.at=true,nil
    local got
    repeat
      yield()
      got=self:press(spots)
      if got and got~="exit" and #seen[got]==0 then
        self:effect(refused)
        got=nil
      end
    until got
    if self.keyed then sub.cursor:hide() end
    sub.shown=false
    yield()
    swap(self,true)
    if got=="exit" then
      sub.buttons,sub.panel,sub.lines=nil,nil,{}
      return
    end
    local one=choose(self,seen[got],{panel=58,rows=6,height=16,x=72,left=56,right=192})
    if one then return one.species end
  end
end

Search.exit,Search.both,Search.only,Search.letters=exit,both,only,letters

local function query(self,wanted)
  local types=wanted.place and wanted.place.types
  if not types and not self.p.flags["2507"] then types=colosseum end
  return {species=wanted.species,types=types}
end

function Search.run(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local main,sub=self.main,self.sub
  local wanted,panel,over={},self.panel,nil
  Menu.away(self)
  self.player=self.p
  while not over do
    self.fadeLevel=16
    main.panel,sub.panel,sub.buttons=56,59,both(self)
    describe(self,wanted)
    sub.lines={function(art)
      art:write(self:text(48),56,24,15,13)
      art:write(self:text(49),56,64,15,13)
    end}
    self.panel=function(s,g,engine,...)
      if engine==main and engine.panel==56 and not ... then return without(s,g,engine,104,140,144) end
      if engine==sub and engine.panel==59 and not ... then return without(s,g,engine,92,132,136) end
      return panel(s,g,engine,...)
    end
    self.alone=function(s,g)
      if sub.panel~=59 then return only(s,g) end
      s:backdrop(g,main)
      s:panel(g,main)
      s:swing(g,main)
      s:lines(g,main)
      s:rows(g,sub)
      s:notice(g,main)
      s:dots(g,sub)
    end
    local dual=self.game.dualScreen
    self:veil({main,sub},false)
    main.shown,sub.shown,self.at=true,true,nil
    main.notice=dual and self:text(124) or nil
    local list
    while not list and not over do
      yield()
      if main.notice and not dual and self:any() then
        main.notice=nil
      else
        local what=self:press(self.game.dualScreen and lower or upper)
        if what=="exit" then over=true
        elseif what=="place" or what=="species" then
          sub.shown=false
          sub.cursor:hide()
          yield()
          swap(self,true)
          sub.buttons=nil
          main.notice=dual and self:text(what=="place" and 113 or 114) or nil
          if what=="place" then wanted.place=wherever(self) else wanted.species=letters(self) end
          describe(self,wanted)
          sub.panel,sub.buttons=59,both(self)
          sub.lines={function(art)
            art:write(self:text(48),56,24,15,13)
            art:write(self:text(49),56,64,15,13)
          end}
          swap(self,false)
          sub.shown,self.at=true,nil
          main.notice=dual and self:text(115) or nil
        elseif what=="ok" then
          if not wanted.place and not wanted.species then
            self:effect(refused)
            main.notice=self:text(116)
          else
            local found,why=Net.wait(self,main,117,function(videos) return videos:list(query(self,wanted)) end)
            if not found then Net.trouble(self,main,why)
            elseif #found==0 then
              self:effect(refused)
              main.notice=self:text(118)
            else list=found end
          end
        end
      end
    end
    main.notice,main.shown,sub.shown=nil,false,false
    if self.keyed then sub.cursor:hide() end
    yield()
    self:veil({main,sub},true)
    main.panel,sub.panel,sub.buttons,main.lines,sub.lines=nil,nil,nil,{},{}
    self.panel=nil
    if list and List.show(self,list,List.kinds.found.title) then over=true end
  end
  self.player=nil
  Menu.home(self)
end

return Search
