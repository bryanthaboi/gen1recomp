-- src/application/vs_recorder/vs_recorder_box_data.c and vs_recorder_box_list.c
local Forms = require("src.core.game4.Forms")
local Identity = require("src.core.game4.Identity")
local Info = require("src.core.game4.recorder.Info")
local List = require("src.core.game4.recorder.List")
local Net = require("src.core.game4.recorder.Net")
local Page = require("src.core.game4.frontier.Page")
local Portrait = require("src.core.game4.battle.Portrait")
local Search = require("src.core.game4.recorder.Search")
local Shiny = require("src.core.game4.battle.Shiny")
local Sound = require("src.core.game4.field.Sound")
local Storage = require("src.core.game4.boxes.Storage")
local Widgets = require("src.core.game4.battle.Widgets")
local Boxes = {}
local yield,floor,min,max=coroutine.yield,math.floor,math.min,math.max
local refused,moved=1404,1394
local boxes,capacity,columns,rows=18,30,6,5
local EGG=494

local send={first=4,
  {24,32,72,64,48,48,name="previous"},
  {184,32,224,64,208,48,name="next"},
  {128,152,224,184,144,168,name="send"},
  {32,152,128,184,48,168,name="exit"},
}
-- With one screen the buttons are where the messages are otherwise.
local sendAlone={first=4,
  {4,161,40,191,22,176,name="previous"},
  {44,161,80,191,62,176,name="next"},
  {176,161,248,191,212,176,name="send"},
  {92,161,164,191,128,176,name="exit"},
}
local listed={first=2,
  {56,16,200,48,132,32,name="profile"},
  {56,64,200,112,132,88,name="open"},
  {80,152,176,184,96,168,name="exit"},
}
local opened={first=1,
  {72,32,184,96,128,64,name="next"},
  {80,152,176,184,96,168,name="exit"},
}
local whole={{0,0,256,192,240,9,name="profile"}}

local function spot(slot) return 110+24*((slot-1)%columns),48+22*floor((slot-1)/columns) end

-- ------- a Box above

local function picture(self,mon)
  local species,form=mon.species,mon.form or 0
  if mon.egg then species,form=EGG,species==490 and 1 or 0 end
  return Portrait.get(self.cart,Forms.look(species,form,mon.pid),false,1,mon.gender==1,mon.shiny and not mon.egg)
end

local function name(self,mon) return self.game.dialogue:message(237,mon.egg and EGG or mon.species,nil,true) end

local function lay(self,box,message)
  local main=self.main
  local at={}
  for _,mon in ipairs(box.mons) do at[mon.slot]=mon end
  self.icons=self.icons or Widgets.new(self.cart)
  self.box=box
  box.at,box.chosen,box.message=at,box.chosen or box.mons[1] and box.mons[1].slot or 1,message
  main.paper=box.wallpaper
  local title=box.name or self.game.dialogue:message(24,6+(box.number or 0))
  main.lines={function(art)
    local mon=at[box.chosen]
    if mon then art:middle(name(self,mon),8,22,72) end
    art:middle(title,120,12,104,15,1)
  end,function(art)
    love.graphics.draw(art:screen(45,1))
    if box.message then art:write(box.message,8,168,15,13) end
  end}
  main.front=function(g)
    for slot=capacity,1,-1 do
      if at[slot] then
        local x,y=spot(slot)
        self.icons:icon(at[slot],x-16,y-16,0)
      end
    end
    if at[box.chosen] then g.draw(picture(self,at[box.chosen]),2,51) end
  end
end

-- Another Box in place of the one that is there.
local function turn(self,build)
  self:turn({self.main},true)
  build()
  self:turn({self.main},false)
end

-- ------- sending one

-- src/application/vs_recorder/vs_recorder_box_data.c:1005
local function own(self,store,number)
  local box={number=number,wallpaper=store:wallpaper(number),name=store:name(number,self.game.dialogue),mons={}}
  if not store:unlocked(box.wallpaper) then box.wallpaper=0 end
  for slot=1,capacity do
    local record=store:inBox(number,slot-1)
    if record then
      local gender=record.gender
      if type(gender)~="number" then gender=Identity.gender(self.cart,record.species,record.pid or 0) end
      box.mons[#box.mons+1]={slot=slot,species=record.species,form=Forms.valid(record.species,record.form),gender=gender,
        shiny=Shiny.of(self.p,record) or nil,egg=record.egg and true or nil,pid=record.pid}
    end
  end
  return box
end

local function arrow(g,ink,x,way)
  g.setColor(ink[14])
  g.polygon("fill",x-8*way,166,x-8*way,186,x+10*way,176)
end

local function sendingAlone(self,g)
  if self.asking then return Search.only(self,g) end
  local main,art=self.main,self.art
  self:paint(g,main)
  if not main.shown or main.notice then return end
  art:with(self.sub.tint.rows,nil,function()
    art:pill(4,161,36,nil,function(gg,ink) arrow(gg,ink,22,-1) end)
    art:pill(44,161,36,nil,function(gg,ink) arrow(gg,ink,62,1) end)
    art:pill(92,161,72,self:text(3))
    art:pill(176,161,72,self:text(53))
  end)
  self:dots(g,self.sub)
end

-- src/application/vs_recorder/vs_recorder_box_data.c:722
local places={}
for i=1,6 do
  local x,y=i%2==1 and 24 or 144,24+40*floor((i-1)/2)
  places[i]={x,y,x+96,y+16,x+8,y+8,name=i}
end
places[7]={80,152,176,184,96,168,name="exit"}
local function kinds(self)
  return {function(art) for i=1,6 do art:middle(self:text(59+i),places[i][1],places[i][2],88) end end}
end

local function pair(self)
  return {{text=self:text(3),anim=0,sheet="box",x=32,y=168},{text=self:text(53),anim=1,sheet="box",x=128,y=168}}
end
local function out(self) return {{text=self:text(3),anim=0,sheet="box",x=80,y=168}} end

local function below(self,panel,buttons,lines)
  local sub=self.sub
  sub.shown=false
  sub.cursor:hide()
  yield()
  self:veil({sub},true,true)
  sub.panel,sub.buttons,sub.lines=panel,buttons,lines
  self:veil({sub},false,true)
  sub.shown,self.at=true,nil
end

-- One of the six categories, or nothing.
local function category(self)
  self.box.message=self.game.dualScreen and self:text(272) or nil
  self.asking=true
  below(self,79,out(self),kinds(self))
  local what
  repeat
    yield()
    what=self:press(places)
  until what
  if what~="exit" then return what-1 end
  below(self,77,pair(self),{})
  self.asking=nil
  self.box.message=self.game.dualScreen and self:text(270) or nil
end

local function upload(self,box,kind)
  local made={category=kind,wallpaper=box.wallpaper,name=box.name,mons={}}
  for i,mon in ipairs(box.mons) do
    made.mons[i]={slot=mon.slot,species=mon.species,form=mon.form,gender=mon.gender,shiny=mon.shiny,egg=mon.egg}
  end
  local ok,why=Net.wait(self,self.main,288,function() return Net.photos(self,"boxes"):send(made,Info.card(self.p)) end)
  if ok then self.boxSent=true else Net.trouble(self,self.main,why,274) end
end

-- src/application/vs_recorder/vs_recorder_box_data.c:1019
function Boxes.send(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local store=Storage.new(self.cart,self.p)
  local number,main=store.active,self.main
  Menu.away(self)
  self.alone=sendingAlone
  local function show() lay(self,own(self,store,number),self.game.dualScreen and self:text(270) or nil) end
  show()
  self:unfold(77,pair(self))
  local kind,over
  repeat
    yield()
    if main.notice then
      if self:any() then main.notice=nil end
    else
      if self.keys.left or self.keys.right then
        self.step=self.keys.left and "previous" or "next"
        self.keys={}
        self:effect(moved)
      end
      local what=self.step or self:press(self.game.dualScreen and send or sendAlone)
      self.step=nil
      if what=="previous" or what=="next" then
        number=(number+(what=="next" and 1 or -1))%boxes
        turn(self,show)
      elseif what=="send" then
        if #self.box.mons==0 then
          if self.game.dualScreen then self.box.message=self:text(271) else main.notice=self:text(271) end
        else kind=category(self) end
      elseif what=="exit" then over=true end
    end
  until kind or over
  self:fold()
  self.alone,self.asking=nil,nil
  if kind then upload(self,self.box,kind) end
  self.box=nil
  Menu.home(self)
end

-- ------- the ones of others

local function top(list) return max(0,min(list.at-3,#list-rows)) end

local function titled(self,row) return row.box.name or self.game.dialogue:message(24,6) end

-- src/application/vs_recorder/vs_recorder_box_list.c:230
local function roster(self,list,kind)
  local main=self.main
  main.panel=3
  main.lines={function(art)
    if self.game.dualScreen then art:middle(self:text(310+kind),32,24,192) else art:write(self:text(60+kind),24,24,15,13) end
    local first=top(list)
    for i=1,min(rows,#list-first) do
      art:write(titled(self,list[first+i]),24,60+24*(i-1),15,13)
      art:write(list[first+i].name,160,60+24*(i-1),15,13)
    end
  end}
  main.front=function(g)
    local first,sign=top(list),self.art:sprite("arrow")
    if first>0 then sign.draw(0,self.time,128,56,1) end
    if first+rows<#list then
      g.push()
      g.translate(0,2*176)
      g.scale(1,-1)
      sign.draw(0,self.time,128,176,1)
      g.pop()
    end
  end
end

local function listAlone(self,g)
  local main,art=self.main,self.art
  self:paint(g,main)
  if not main.shown then return end
  if self.box then
    art:with(self.sub.tint.rows,nil,function() art:pill(188,161,64,self:text(3)) end)
  elseif self.shownProfile then
    art:with(main.tint.words,nil,function() art:middle(self:text(122),32,1,192) end)
  else
    art:with(self.sub.tint.rows,nil,function()
      art:pill(92,17,84,self:text(121))
      art:pill(178,17,62,self:text(3))
    end)
  end
end

local function buttons(self)
  return {function(art)
    art:middle(self:text(self.shownProfile and 122 or 121),64,24,128)
    art:middle(self:text(59),64,80,128)
  end}
end

-- src/application/vs_recorder/vs_recorder_box_list.c:356
local function visit(self,row,kind)
  local main,sub=self.main,self.sub
  local box=row.box
  local cursor=main.cursor
  box.chosen=nil
  local function choose(slot)
    box.chosen=slot
    local x,y=spot(slot)
    cursor:aim(x,y+4)
    cursor.on,cursor.seen=true,true
    if not box.at[slot].egg then Sound.cry(self,box.at[slot]) end
  end
  lay(self,box,self:text(28+kind,row.name))
  local first,second=self:text(34):match("^([^\n]*)\n?(.*)$")
  self:unfold(75,out(self),{function(art) art:middle(first,96,48,64) art:middle(second,96,64,64) end})
  cursor:place(spot(box.chosen))
  choose(box.chosen)
  local over
  repeat
    yield()
    local touch,single,slot=self.keys.touch,not self.game.dualScreen,nil
    if touch and single then
      if Page.within(touch,188,161,252,191) then
        self:confirm()
        over=true
      elseif Page.within(touch,92,36,252,156) then
        for i=1,capacity do
          local x,y=spot(i)
          if box.at[i] and Page.within(touch,x-12,y-11,x+11,y+10) then slot=i end
        end
        self:confirm()
      end
    else
      if single and self.keys.a then self:confirm() slot=0
      elseif single and self.keys.b then self:confirm() over=true
      elseif self.keys.left or self.keys.right then slot=self.keys.left and -1 or 0 self:effect(moved)
      elseif not single then
        local what=self:press(opened)
        if what=="next" then slot=0 elseif what=="exit" then over=true end
      end
    end
    if slot==0 or slot==-1 then
      local way=slot==0 and 1 or -1
      slot=box.chosen
      repeat slot=(slot-1+way)%capacity+1 until box.at[slot]
    end
    if slot then choose(slot) end
  until over
  cursor:hide()
  self:fold()
  self.box=nil
  sub.cursor:hide()
end

local function move(self,list,by)
  local at=max(1,min(#list,list.at+by))
  if at~=list.at then
    list.at=at
    self:effect(moved)
  end
  self.main.cursor:aim(16,68+24*(at-1-top(list)))
end

local function pick(self,list)
  local keys,touch=self.keys,self.keys.touch
  local single=not self.game.dualScreen
  if self.shownProfile then
    if keys.b then self.at=1 self.keys={a=true} end
    return self:press(single and whole or listed)
  end
  if touch and single then
    if Page.within(touch,178,17,240,47) then self:confirm() return "exit" end
    if Page.within(touch,92,17,176,47) then self:confirm() return "profile" end
    if Page.within(touch,96,48,160,56) then return move(self,list,-1) end
    if Page.within(touch,96,176,160,192) then return move(self,list,1) end
    for i=1,min(rows,#list) do
      if Page.within(touch,8,57+24*(i-1),248,80+24*(i-1)) then
        list.at=top(list)+i
        self:confirm()
        return "open"
      end
    end
  elseif touch then return self:press(listed) end
  if keys.up or keys.down then move(self,list,keys.up and -1 or 1)
  elseif keys.left or keys.right then move(self,list,keys.left and -rows or rows)
  elseif keys.a then self:confirm() return "open"
  elseif keys.b then self:confirm() return "exit" end
  local by=List.drag(self)
  if by~=0 then move(self,list,by) end
end

local function browse(self,list,kind)
  local main,sub=self.main,self.sub
  list.at=1
  while true do
    self.alone,self.shownProfile=listAlone,false
    roster(self,list,kind)
    self:unfold(78,out(self),buttons(self))
    sub.front=#list>1 and function() if not self.shownProfile then List.strips(self) end end or nil
    main.cursor:show(16,68+24*(list.at-1-top(list)))
    local what
    repeat
      yield()
      what=pick(self,list)
      if what=="profile" then
        self.shownProfile=not self.shownProfile
        main.cursor:hide()
        if not self.game.dualScreen then sub.cursor:hide() end
        turn(self,function()
          if self.shownProfile then Info.profile(self,list[list.at]) else roster(self,list,kind) end
        end)
        if not self.shownProfile then main.cursor:show(16,68+24*(list.at-1-top(list))) end
        what=nil
      end
    until what
    main.cursor:hide()
    sub.front=nil
    self:fold()
    self.shownProfile=false
    if what=="exit" then break end
    visit(self,list[list.at],kind)
  end
  self.alone,self.shownProfile=nil,nil
end

-- src/application/vs_recorder/vs_recorder_box_data.c:1113
function Boxes.view(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local main,sub=self.main,self.sub
  Menu.away(self)
  while true do
    self.alone=Search.only
    self.fadeLevel=16
    self:unfold(79,out(self),kinds(self))
    main.notice=self.game.dualScreen and self:text(275) or nil
    local what
    repeat
      yield()
      what=self:press(places)
    until what
    main.notice,sub.shown=nil,false
    self:fold()
    self.alone=nil
    if what=="exit" then break end
    local list,why=Net.wait(self,main,289,function() return Net.photos(self,"boxes"):list({category=what-1}) end)
    if not list then
      Net.trouble(self,main,why)
      break
    elseif #list==0 then Net.tell(self,main,294)
    else browse(self,list,what-1) end
  end
  Menu.home(self)
end

function Boxes.run(self) Boxes[self.selection](self) end

return Boxes
