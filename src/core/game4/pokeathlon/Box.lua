-- Choosing the three Pokémon for a course from the Boxes and the party
-- (box_mon_selector.c below, pokeathlon_box.c above). The result is the list of
-- three records, or false when the player cancels.
local Data=require("src.core.game4.pokeathlon.Data")
local Portrait=require("src.core.game4.battle.Portrait")
local Roster=require("src.core.game4.battle.Roster")
local Identity=require("src.core.game4.Identity")
local Shiny=require("src.core.game4.battle.Shiny")
local Save=require("src.core.game4.pokeathlon.Save")
local Stats=require("src.core.game4.pokeathlon.Stats")
local floor=math.floor
local g=love and love.graphics
local Box={}
Box.__index=Box
local path,info,rating="a/1/5/1","a/2/4/1","a/1/6/2"
local party,pages,picks=18,19,3
local sounds={take=1515,place=1514,release=1523}
-- Which row above each performance is in: power, skill, speed, jump, stamina.
local rows={1,3,2,4,0}

-- juice(slot) is what an Aprijuice left the Pokémon at that place in the party.
function Box.new(ui,course,supreme,juice)
  Roster.prepare(ui.cart,ui.player)
  local self=setmetatable({ui=ui,course=course,supreme=supreme,juice=juice or function() end,page=party,
    slots=(Roster.boxSlots(ui.player)),panel="box",index=0,picked={},infos={},pressed={}},Box)
  self.art=ui:sprites(path,5,8,7,6)
  self.panel="party"
  ui:dim(-1,0);ui:dim(0,6)
  return self
end

function Box:record(page,slot)
  if page==party then return self.ui.player.party[slot+1] end
  return self.slots[page*30+slot+1]
end
local function count(self)
  local n=0
  for i=0,picks-1 do if self.picked[i] then n=n+1 end end
  return n
end
-- Whether a place can be taken from: "yes", "picked" or nil.
function Box:state(page,slot)
  if page==party and slot>5 then return end
  local mon=self:record(page,slot)
  if not mon or mon.egg then return end
  for i=0,picks-1 do
    local pick=self.picked[i]
    if pick and pick.page==page and pick.slot==slot then return "picked" end
  end
  return "yes"
end

local function boxPlace(i) return 20+i%6*24,40+floor(i/6)*24 end
local function pickPlace(i) return 212,40+i*40 end

function Box:turn(by)
  self.page=(self.page+by)%pages
  self.pressed[by]=self.ui.tick
  self.ui:effect(self.ui.sounds.select)
  if self.page==party and self.panel=="box" then self.panel,self.index="party",self.index%6
  elseif self.page~=party and self.panel=="party" then self.panel="box" end
end

-- ------- taking and placing

function Box:take(from,index)
  local source=from=="box" and {page=self.page,slot=index} or self.picked[index]
  self.held={from=from,index=index,page=source.page,slot=source.slot,mon=self:record(source.page,source.slot)}
end
function Box:back()
  local held=self.held
  self.held=nil
  if held.from=="box" then self.panel,self.index=self.page==party and "party" or "box",held.index
  else self.panel,self.index="picks",held.index end
end
function Box:drop(pick)
  local held=self.held
  if held.from=="picks" and self.picked[pick] then return self:back() end
  self.ui:effect(sounds.place)
  if held.from=="picks" then self.picked[held.index]=nil end
  self.picked[pick]={page=held.page,slot=held.slot,mon=held.mon}
  self.held,self.last=nil,pick
  self.panel,self.index="picks",pick
  if count(self)==picks then self:ask("confirm",2) end
end
function Box:remove(pick)
  local old=self.picked[pick]
  self.picked[pick]=nil
  if old.page~=self.page then
    local x,y=pickPlace(pick)
    self.burst={x=x,y=y,at=self.ui.tick}
  end
end
function Box:ask(kind,number) self.question,self.no,self.text=kind,false,self.ui:text(298,number) end
function Box:answer(yes)
  local ui,kind=self.ui,self.question
  self.question=nil
  ui:effect(ui.sounds.select)
  if kind=="remove" then
    if yes then
      local pick=self.held.index
      self.held=nil
      self:remove(pick)
      self.panel,self.index="picks",pick
    else self:back() end
  elseif yes then
    local list={}
    for i=0,picks-1 do list[i+1]={mon=self.picked[i].mon,slot=self.picked[i].page==party and self.picked[i].slot+1 or nil} end
    self:leave(list)
  else self:remove(self.last) end
end
function Box:leave(result)
  self.leaving=true
  self.ui:dim(-1,6)
  self.answered=result
end
function Box:cancel()
  self.panel,self.index="cancel",0
  self.cancelled=true
  self.ui:effect(self.ui.sounds.select)
  self:leave(false)
end

function Box:tick()
  if self.leaving then
    if not next(self.ui.fades) then self.result,self.done=self.answered,true end
    return
  end
  local held=self.held
  if held and held.touch then
    local at=self.ui.held
    if at then held.x,held.y=at.x,at.y
    else
      local x,y=held.x,held.y
      for i=0,picks-1 do
        if (held.from=="box" or not self.picked[i]) and x>=192 and x<224 and y>=32+i*40 and y<56+i*40 then
          return self:drop(i)
        end
      end
      if held.from=="picks" and x>=8 and x<151 and y>=32 and y<151 then
        self.held=nil
        self:remove(held.index)
        self.panel,self.index="picks",held.index
      else self:back() end
    end
  end
end

-- ------- input

-- Where the cursor goes when it leaves a panel (grid_cursor.c).
function Box:move(dx,dy)
  local panel,index=self.panel,self.index
  local wide,high=6,panel=="party" and 1 or 5
  local function toBox(x,y)
    if self.page==party then self.panel,self.index="party",x else self.panel,self.index="box",y*6+x end
  end
  if panel=="box" or panel=="party" then
    local x,y=index%6+dx,floor(index/6)+dy
    if x<0 or x>=wide then
      local row=y
      self.panel,self.index="picks",row<2 and 0 or row==2 and 1 or 2
    elseif y<0 or y>=high then self.panel,self.index="page",0
    else self.index=y*6+x end
  elseif panel=="page" then
    if dy~=0 then toBox(2,dy<0 and 4 or 0) end
  elseif panel=="picks" then
    if dx~=0 then toBox(dx<0 and 5 or 0,({[0]=0,2,3})[index])
    elseif index+dy>2 then self.panel,self.index="cancel",0
    elseif index+dy>=0 then self.index=index+dy end
  elseif panel=="place" then
    if index+dy>=0 and index+dy<picks then self.index=index+dy end
  elseif panel=="cancel" then
    if dx<0 then toBox(5,4) elseif dy<0 then self.panel,self.index="picks",2 end
  end
  if panel~=self.panel or index~=self.index then self.ui:effect(self.ui.sounds.select) end
end

function Box:key(key)
  if self.leaving or self.held and self.held.touch then return end
  if self.question then
    if key=="up" or key=="down" then
      if self.no~=(key=="down") then self.no=key=="down";self.ui:effect(self.ui.sounds.select) end
    elseif key=="z" then self:answer(not self.no)
    elseif key=="x" then self:answer(false) end
    return
  end
  local steps={left={-1,0},right={1,0},up={0,-1},down={0,1}}
  if steps[key] then
    if self.panel=="page" and steps[key][1]~=0 then return self:turn(steps[key][1]) end
    self:move(steps[key][1],steps[key][2])
  elseif key=="z" then
    if self.panel=="cancel" then self:cancel()
    elseif self.panel=="place" then self:drop(self.index)
    elseif self.panel=="picks" then
      if self.picked[self.index] then
        self:take("picks",self.index)
        self.ui:effect(self.ui.sounds.decide)
        self:ask("remove",4)
      end
    elseif self.panel~="page" and self:state(self.page,self.index)=="yes" then
      self:take("box",self.index)
      self.ui:effect(self.ui.sounds.decide)
      self.panel="place"
      for i=picks-1,0,-1 do if not self.picked[i] then self.index=i end end
    end
  elseif key=="x" then
    if self.panel=="place" then
      self.ui:effect(self.ui.sounds.select)
      self:back()
    elseif self.panel=="cancel" then self:cancel()
    else
      self.panel,self.index="cancel",0
      self.ui:effect(self.ui.sounds.select)
    end
  end
end

local function near(x,y,cx,cy,w,h) return x>=cx-w/2 and x<cx+w/2 and y>=cy-h/2 and y<cy+h/2 end
function Box:touch(x,y)
  if self.leaving or self.held and not self.question then return end
  if self.question then
    if x>=200 and x<248 then
      if y>=120 and y<152 then self:answer(true) elseif y>=152 and y<184 then self:answer(false) end
    end
    return
  end
  for i=0,self.page==party and 5 or 29 do
    local cx,cy=boxPlace(i)
    if near(x,y,cx,cy,24,24) then
      self.panel,self.index=self.page==party and "party" or "box",i
      if self:state(self.page,i)=="yes" then
        self.ui:effect(sounds.take)
        self:take("box",i)
        self.held.touch,self.held.x,self.held.y=true,x,y
      end
      return
    end
  end
  for i=0,picks-1 do
    local cx,cy=pickPlace(i)
    if near(x,y,cx,cy+4,24,24) then
      self.panel,self.index="picks",i
      if self.picked[i] then
        self.ui:effect(sounds.take)
        self:take("picks",i)
        self.held.touch,self.held.x,self.held.y=true,x,y
      end
      return
    end
  end
  if near(x,y,224,176,50,32) then self:cancel()
  elseif near(x,y,16,16,32,32) then self:turn(-1)
  elseif near(x,y,144,16,32,32) then self:turn(1) end
end

-- ------- drawing

function Box:icon(mon,x,y,alpha,time)
  g.setColor(1,1,1,alpha or 1)
  self.ui:icon(mon,x-16,y-16,time or self.ui.tick/30)
  g.setColor(1,1,1)
end

function Box:bottom()
  local ui,art=self.ui,self.art
  g.draw(ui:image(path,2,1,0,{bank=-1,key="box"}),0,0)
  if self.page==party then
    local px,py,pw,ph=g.getScissor()
    local x1,y1=g.transformPoint(0,0)
    local x2,y2=g.transformPoint(160,160)
    g.setScissor(x1,y1,x2-x1,y2-y1)
    g.draw(ui:image(path,2,3,0,{bank=-1,key="party"}),0,0)
    if px then g.setScissor(px,py,pw,ph) else g.setScissor() end
  end
  ui:write(ui:text(self.page==party and 298 or 24,self.page==party and 1 or 6+self.page),80,8,{align="center"})
  local function arrow(by,seq,x)
    local at=self.pressed[by]
    local now=at and ui.tick-at or 0
    if at and art:over(seq+1,now) then self.pressed[by],at=nil,nil end
    art:draw(at and seq+1 or seq,now,x,16)
  end
  arrow(-1,0,16);arrow(1,2,144)
  art:draw(self.cancelled and 5 or 4,ui.tick,224,176)
  ui:write(ui:text(298,0),224,168,{font=ui.bold,align="center",ink=15,shade=1})
  for i=0,self.page==party and 5 or 29 do
    local mon=self:record(self.page,i)
    if mon then
      local x,y=boxPlace(i)
      local held=self.held and self.held.from=="box" and self.held.index==i
      local faded=mon.egg or held or self:state(self.page,i)=="picked"
      self:icon(mon,x,y,faded and .6)
      if self:state(self.page,i)=="picked" then art:draw(6,ui.tick,x-8,y-4) end
    end
  end
  for i=0,picks-1 do
    local pick=self.picked[i]
    if pick and not (self.held and self.held.from=="picks" and self.held.index==i) then
      self:icon(pick.mon,pickPlace(i))
    end
  end
  if self.burst then
    local at=ui.tick-self.burst.at
    if art:over(50,at) then self.burst=nil else art:draw(50,at,self.burst.x,self.burst.y) end
  end
  local x,y
  if self.held and self.held.touch then x,y=self.held.x,self.held.y
  elseif self.panel=="page" then x,y=80,16
  elseif self.panel=="cancel" then x,y=224,176
  elseif self.panel=="box" or self.panel=="party" then x,y=boxPlace(self.index)
  else x,y=pickPlace(self.index) end
  if self.held then self:icon(self.held.mon,x,y-4) end
  art:draw(self.held and 46 or 45,ui.tick,x,y)
  if self.question then
    g.setColor(0,0,0,7/16)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
    ui:frame(16,168,21,2)
    ui:write(self.text,16,168,{font=self.question=="confirm" and ui.speech or ui.font})
    g.push();g.translate(-8,40);ui.game.hud:yesNo(self.no);g.pop()
  end
end

-- The Pokémon under the cursor, with its performance today.
function Box:focus()
  if self.held then return self.held.mon,self.held.page,self.held.slot end
  if self.panel=="picks" and self.picked[self.index] then
    local pick=self.picked[self.index]
    return pick.mon,pick.page,pick.slot
  end
  if (self.panel=="box" or self.panel=="party") and self:state(self.page,self.index)=="yes" and count(self)<picks then
    return self:record(self.page,self.index),self.page,self.index
  end
end
function Box:details(mon,page,slot)
  if not self.infos[mon] then
    Identity.prepare(self.ui.cart,mon)
    local juice=page==party and self.juice(slot+1)
    self.infos[mon]={today=Stats.today(self.ui.cart,mon,juice),juice=juice or {0,0,0,0,0},shiny=Shiny.of(self.ui.player,mon)}
  end
  return self.infos[mon]
end

function Box:top()
  local ui=self.ui
  g.draw(ui:image(info,1,2,0),0,0)
  ui:write(ui:text(278,0,{ui:text(313,self.course)}),8,8)
  if self.supreme then ui:write(ui:text(278,1),176,8) end
  local mon,page,slot=self:focus()
  if not mon then return end
  local about=self:details(mon,page,slot)
  g.draw(ui:image(info,1,3,0),0,0)
  local stars,medal=ui:sprites(rating,65,66,67,68),ui:sprites(info,4,7,6,5)
  g.draw(Portrait.get(ui.cart,Portrait.of(mon),false,1,mon.gender==1,about.shiny),8,32)
  local species=Data.text(ui.game,237,mon.species)
  ui:write(mon.nickname or species,8,120)
  if mon.gender==0 then ui:write(ui:text(278,2),76,120,{ink=7,shade=8})
  elseif mon.gender==1 then ui:write(ui:text(278,3),76,120,{ink=3,shade=4}) end
  for i,number in ipairs({8,4,6,5,7}) do ui:write(ui:text(278,number),104,24+i*16) end
  ui:write(ui:text(278,9,{species}),8,152)
  for i=1,5 do
    local y=rows[i]*16+48
    if about.juice[i]~=0 then stars:draw(about.juice[i]>0 and 4 or 5,ui.tick,96,y) end
    for j,pose in ipairs(Stats.row(about.today,i)) do if pose then stars:draw(pose,0,152+j*16,y) end end
  end
  for course=0,4 do
    if Save.hasMedal(ui.player,mon.species,course) then medal:draw(course,0,104+course*32,168) end
  end
end

return Box
