-- src/application/vs_recorder/vs_recorder_video_list.c
local Net = require("src.core.game4.recorder.Net")
local Page = require("src.core.game4.frontier.Page")
local Video = require("src.core.game4.recorder.Video")
local Widgets = require("src.core.game4.battle.Widgets")
local List = {}
local yield,min,max=coroutine.yield,math.min,math.max
local rows,middle=5,2
local moved=1394

local function range(first,last)
  local out={}
  for i=first,last do out[#out+1]=i end
  return out
end
-- asm/vs_recorder_screen_data.s
local kinds={
  newest={title=123,wait=292,none=118,query={}},
  colosseum={title=97,wait=279,none=300,query={top=true,types=range(0,14)}},
  frontier={title=98,wait=279,none=300,query={top=true,types=range(15,32)}},
  found={title=126},
}

local function top(list) return max(0,min(list.at-1-middle,#list-rows)) end

local function icons(self,list)
  local first=top(list)
  self.icons=self.icons or Widgets.new(self.cart)
  for i=1,min(rows,#list-first) do
    local own=list[first+i].cast[1]
    local half=list[first+i].four and list[first+i].cast[2] or {}
    for at=1,6 do
      local mon=own[at] or list[first+i].four and half[at-3]
      if mon then self.icons:icon(mon,104+24*(at-1)-16,72+24*(i-1)-20,0) end
    end
  end
  local arrow=self.art:sprite("arrow")
  if first>0 then arrow.draw(0,self.time,128,64,1) end
  if first+rows<#list then
    love.graphics.push()
    love.graphics.translate(0,2*184)
    love.graphics.scale(1,-1)
    arrow.draw(0,self.time,128,184,1)
    love.graphics.pop()
  end
end

local function words(self,list,title)
  return function(art)
    art:write(title,24,24,15,13)
    local first=top(list)
    for i=1,min(rows,#list-first) do
      local n,y=tostring(first+i),68+24*(i-1)
      art:write(n,32-art.font:width(n),y,15,13)
      art:write(self:text(99),32,y,15,13)
      art:write(list[first+i].name,38,y,15,13)
    end
  end
end

local function strips(self,x,x2)
  local bar=self.art:sprite("exit")
  bar.draw(5,self.time,x or 24,72,1)
  bar.draw(5,self.time,x2 or 232,72,1)
end
List.strips=strips

-- How many rows the stylus has gone at the edge of the touch screen.
function List.drag(self)
  local x,y=self:stylus()
  if not x or not self.game.dualScreen or y<8 or y>128 or not (x>=8 and x<=32 or x>=224 and x<=248) then
    self.held=nil
    return 0
  end
  if not self.held then self.held=y return 0 end
  if math.abs(y-self.held)<16 then return 0 end
  local by=y<self.held and -1 or 1
  self.held=y
  return by
end

local function alone(self,g)
  local main,art=self.main,self.art
  self:paint(g,main)
  if main.shown then
    art:with(self.sub.tint.rows,nil,function() art:pill(180,26,62,self:text(3)) end)
  end
end

local function move(self,list,by)
  local at=max(1,min(#list,list.at+by))
  if at~=list.at then
    list.at=at
    self:effect(moved)
  end
  self.main.cursor:aim(16,76+24*(at-1-top(list)))
end

local function pick(self,list)
  local keys,touch=self.keys,self.keys.touch
  local single=not self.game.dualScreen
  if touch then
    if single then
      if Page.within(touch,180,26,242,56) then self:confirm() return "exit" end
      if Page.within(touch,96,56,160,68) then move(self,list,-1) return end
      if Page.within(touch,96,180,160,192) then move(self,list,1) return end
      for i=1,min(rows,#list) do
        if Page.within(touch,8,64+24*(i-1),248,87+24*(i-1)) then
          list.at=top(list)+i
          self:confirm()
          return "open"
        end
      end
    elseif Page.within(touch,80,32,176,96) then self:confirm(touch[1],touch[2]) return "open"
    elseif Page.within(touch,80,152,176,184) then self:confirm(touch[1],touch[2]) return "exit" end
  end
  if keys.up or keys.down then move(self,list,keys.up and -1 or 1)
  elseif keys.left or keys.right then move(self,list,keys.left and -rows or rows)
  elseif keys.a then self:confirm() return "open"
  elseif keys.b then self:confirm() return "exit" end
  local by=List.drag(self)
  if by~=0 then move(self,list,by) end
end

-- A list in front of nothing, for as long as the player looks at it. True once
-- one of the videos was saved.
function List.show(self,list,title)
  local main,sub=self.main,self.sub
  list.at=1
  while true do
    self.fadeLevel,self.alone=16,alone
    main.panel,sub.panel=4,7
    main.lines={words(self,list,self:text(title))}
    sub.lines={function(art) art:middle(self:text(95):match("^[^\n]*"),88,48,80) art:middle(self:text(95):match("\n(.*)") or "",88,64,80) end}
    sub.buttons={{text=self:text(3),anim=0,sheet="exit",x=80,y=168}}
    sub.front=#list>1 and function() strips(self) end or nil
    self:veil({main,sub},false)
    main.front=function() icons(self,list) end
    main.shown,sub.shown=true,true
    main.cursor:show(16,76+24*(list.at-1-top(list)))
    local what
    repeat
      yield()
      what=pick(self,list)
    until what
    main.cursor:hide()
    main.shown,sub.shown,main.front,sub.front=false,false,nil,nil
    yield()
    self:veil({main,sub},true)
    main.panel,sub.panel,sub.buttons,main.lines,sub.lines=nil,nil,nil,{},{}
    self.alone=nil
    if what=="exit" then return false end
    local row=list[list.at]
    row.online=true
    if Video.show(self,row) then return true end
  end
end

function List.run(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local kind=kinds[self.selection]
  Menu.away(self)
  local list,why=Net.wait(self,self.main,kind.wait,function(videos) return videos:list(kind.query) end)
  if not list then Net.trouble(self,self.main,why)
  elseif #list==0 then Net.tell(self,self.main,kind.none)
  else List.show(self,list,kind.title) end
  Menu.home(self)
end
List.kinds=kinds

return List
