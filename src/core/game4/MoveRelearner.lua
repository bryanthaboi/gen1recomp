-- The screen of the Move Maniac and of the tutors who ask for friendship
-- (move_relearner_app.c). It runs as a coroutine that yields once per 30 Hz
-- update, in the order of the original's states. The list is on the lower
-- screen, and what the Pokémon knows on the upper.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Forms = require("src.core.game4.Forms")
local ForgetMove = require("src.core.game4.ForgetMove")
local Input = require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Portrait = require("src.core.game4.battle.Portrait")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Shiny = require("src.core.game4.battle.Shiny")
local Sound = require("src.core.game4.field.Sound")
local TileMap = require("src.core.game4.TileMap")
local Widgets = require("src.core.game4.battle.Widgets")
local Relearner = {}
Relearner.__index = Relearner

local path, bank, rate, shown = "a/1/1/0", 747, 30, 4
local learned, poof = 1184, 1510
local yield, floor = coroutine.yield, math.floor
-- What the cursor can be on, besides rows 1 to 4.
local DOWN, UP, RETURN, TEACH = 5, 6, 7, 8

-- Every move a Pokémon has learned by its level and doesn't know now, in the
-- order it learns them (GetEligibleLevelUpMoves).
function Relearner.moves(cart,record)
  local learn=Binary.reader(cart:member("a/0/3/3",Forms.index(record.species,record.form)))
  local list,known={},{}
  for _,id in ipairs(record.moves) do known[id]=true end
  for offset=0,learn.size-2,2 do
    local entry=learn.u16(offset)
    if entry==65535 then break end
    local id=entry%512
    if floor(entry/512)<=record.level and not known[id] then
      known[id]=true
      list[#list+1]=id
    end
  end
  return list
end

local function wait(ticks) for _=1,ticks do yield() end end

-- BeginAppScreenFade: both screens, in six steps.
local function fade(self,out)
  for i=1,6 do
    self.black=out and i/6 or 1-i/6
    yield()
  end
end

local function pressed(self)
  repeat
    self.key,self.touch=nil,nil
    yield()
  until self.key=="z" or self.key=="x" or self.touch
end

local function fanfare(self)
  local audio=self.game.audio
  if not audio then return end
  if audio.fanfare then audio:fanfare(learned) end
  while audio.fanfarePlaying and audio:fanfarePlaying() do yield() end
end

-- Messages 0 to 10 are the tutors', and the same ones from 11 on the Move
-- Maniac's. The printer waits for a button at every break of a page.
local function say(self,id,values)
  local text=self.game.dialogue:message(bank,id+(self.tutor and 0 or 11),
    values or {self.name,self:moveName()},true)
  local settings=self.game.player.settings
  local speed=TextSpeed(settings)
  for page,stop in text:gmatch("([^\r]+)(\r?)") do
    -- "1, 2, and... ... Poof!" takes a break after every beat.
    local beats=id==5 and page:find("^1") and {1,4,9,13}
    self.text,self.printed,self.fast=page,0,nil
    repeat
      self.key,self.touch=nil,nil
      yield()
      if self.key=="z" or self.key=="x" or self.touch then self.fast=true end
      local held=Input.state and (Input:isDown("a") or Input:isDown("b"))
      self.printed=self.printed+((self.fast or held) and 60 or speed)/rate
      local beat=beats and beats[1]
      if beat and self.printed>=beat then
        self.printed=beat
        table.remove(beats,1)
        wait(10)
      end
    until self.printed>=#page
    if beats then
      Sound.effect(self.game,poof)
      local audio=self.game.audio
      while audio and audio.effectPlaying and audio:effectPlaying(poof) do yield() end
    elseif id==6 then fanfare(self) end
    if stop~="" then
      self.arrow=self.tick
      pressed(self)
      self.arrow=nil
      Sound.effect(self.game,Sound.select)
    end
  end
end

-- The other screen parts darken behind the two buttons.
local function ask(self,id,values)
  say(self,id,values)
  self.no=false
  local yes
  repeat
    self.key,self.touch=nil,nil
    yield()
    local key,t=self.key,self.touch
    if key=="up" or key=="down" then
      Sound.effect(self.game,Sound.select)
      self.no=not self.no
    elseif key=="z" then yes=not self.no
    elseif key=="x" then self.no,yes=true,false
    elseif t and t.x>=208 and t.y>=80 and t.y<144 then
      self.no=t.y>=112
      yes=not self.no
    end
  until yes~=nil
  Sound.effect(self.game,Sound.prompt)
  self.chosen=self.tick
  wait(9)
  self.no,self.chosen=nil,nil
  return yes
end

-- ------- the list

function Relearner:move() return self.list[self.scroll+self.row] end
function Relearner:moveName() return self.game.dialogue:message(750,self:move() or 0) end

local function rows(self,selected)
  for i=1,shown do
    self.lower:copy(3,0,i==selected and 8 or i>#self.list and 4 or 0,16,4,0,4*i)
  end
end

local function teachable(self,on)
  self.active=on
  self.lower:copy(3,on and 8 or 0,12,8,4,15,20)
end

local function animate(self,down,up) self.down,self.up,self.moved=down,up,self.tick end

-- by is one row down or up. The arrows also show which way still goes on.
local function scroll(self,by)
  self.scroll=self.scroll+by
  local more=self.scroll+shown<#self.list
  if by>0 then animate(self,more and 1 or 3,4)
  else animate(self,0,self.scroll==0 and 7 or 5) end
end

-- The two arrows count only once there are four moves.
local function scrolls(self,by)
  if by>0 then return self.scroll+shown<#self.list end
  return self.scroll>0
end

local function plain(self)
  teachable(self,false)
  rows(self)
end

local function effect(self) Sound.effect(self.game,Sound.prompt) end

local function steer(self,key)
  local by=key=="down" and 1 or -1
  -- Below RETURN there is nothing.
  if self.at==RETURN then
    if by>0 then return end
    self.at,self.row=shown,shown
  elseif by>0 and self.at==shown then
    if scrolls(self,1) then scroll(self,1) else self.at=RETURN end
  elseif by<0 and self.at==1 then
    plain(self)
    if not scrolls(self,-1) then return end
    scroll(self,-1)
  else
    self.at=self.at+by
    self.row=self.at
  end
  effect(self)
  plain(self)
  self.info=self.at~=RETURN and self:move() or nil
end

local function touched(self)
  local t=self.touch
  if not t then return end
  if t.x<128 and t.y>=32 and t.y<160 then return floor(t.y/32) end
  if t.x<40 and t.y>=168 then return scrolls(self,1) and DOWN or nil end
  if t.x<80 and t.y>=168 then return scrolls(self,-1) and UP or nil end
  if t.y<166 then return end
  if t.x>=192 then return RETURN end
  if t.x>=120 and t.x<184 and self.active then return TEACH end
end

local function flash(self,x)
  self.lower:bank(7,x,20,8,4)
  wait(5)
  self.lower:bank(0,x,20,8,4)
  wait(2)
end

local function giveUp(self)
  effect(self)
  plain(self)
  flash(self,24)
  local yes=ask(self,2)
  if not yes then self.text=nil end
  return yes
end

-- Returns whether to ask for the move, or to leave, by "teach" or "leave".
local function pick(self)
  repeat
    self.key,self.touch=nil,nil
    yield()
    local key,at=self.key,touched(self)
    if key=="up" or key=="down" then steer(self,key)
    elseif key=="z" then
      if self.at==RETURN then
        if giveUp(self) then return "leave" end
      elseif self:move() then
        effect(self)
        rows(self,self.at)
        return "teach"
      end
    elseif key=="x" or not key and at==RETURN then
      if giveUp(self) then return "leave" end
    elseif not key and at==TEACH then
      effect(self)
      self.at=self.row
      flash(self,15)
      return "teach"
    elseif not key and (at==DOWN or at==UP) then
      effect(self)
      scroll(self,at==DOWN and 1 or -1)
      plain(self)
      self.at,self.info=self.row,self:move()
    elseif not key and at then
      self.at,self.row=at,at
      self.info=self:move()
      if self.info then effect(self) end
      rows(self,self.info and at)
      teachable(self,self.info~=nil)
    end
  until false
end

-- ------- a move

local function forget(self)
  fade(self,true)
  local slot,closed
  self.child=ForgetMove.new(self.game,self.record,self:move(),function(i) slot,closed=i,true end)
  while not closed do yield() end
  self.child,self.text=nil,nil
  self.mon=Roster.mon(self.game.cart,self.record)
  teachable(self,false)
  self.at=self.row
  rows(self,self.row)
  animate(self)
  fade(self)
  return slot
end

-- Full PP and no PP Ups, in the place of an older move or a free one.
local function teach(self,slot)
  local record,id=self.record,self:move()
  local old=record.moves[slot]
  if old then
    record.pp[tostring(old)]=nil
    if record.ppUps then record.ppUps[tostring(old)]=nil end
  end
  record.pp=record.pp or {}
  record.pp[tostring(id)]=nil
  record.moves[slot]=id
  Rules.move(self.game.cart,id,record.pp)
  self.result=0
  return true
end

-- Returns true once it is settled, one way or the other.
local function learn(self)
  if #self.record.moves<shown then
    if ask(self,1) then
      say(self,3)
      return teach(self,#self.record.moves+1)
    end
    self.text=nil
    if not self.active then rows(self) end
    return
  end
  while true do
    local more=ask(self,4)
    while more do
      local slot=forget(self)
      if not slot then more=false
      else
        local old=self.game.dialogue:message(750,self.record.moves[slot])
        if ask(self,10,{old}) then
          say(self,5,{self.name,old})
          say(self,6)
          return teach(self,slot)
        end
      end
    end
    if ask(self,7) then
      say(self,8)
      return true
    end
  end
end

local function run(self)
  fade(self)
  repeat until pick(self)=="leave" or learn(self)
  fade(self,true)
end

-- move is what a tutor teaches. Without one the Pokémon picks from what it
-- once knew. done gets 0 when it learned the move, else 255.
function Relearner.new(game,record,move,done)
  local cart=game.cart
  local self=setmetatable({game=game,record=record,seen={},tutor=move~=nil,done=done,
    list=move and {move} or Relearner.moves(cart,record),mon=Roster.mon(cart,record),
    name=record.nickname or game.dialogue:message(237,record.species),
    result=255,row=1,at=1,scroll=0,tick=0,clock=0,black=1},Relearner)
  self.lower=TileMap.new(cart,path,2,1,0)
  self.info=self:move()
  plain(self)
  animate(self)
  self.thread=coroutine.create(run)
  return self
end

function Relearner:step()
  if not self.thread then return end
  self.tick=self.tick+1
  local ok,problem=coroutine.resume(self.thread,self)
  if not ok then error(debug.traceback(self.thread,problem),0) end
  if coroutine.status(self.thread)=="dead" then
    self.thread=nil
    self.done(self.result)
  end
end

function Relearner:update(dt)
  self.clock=self.clock+dt*rate
  while self.thread and self.clock>=1-1e-6 do
    self.clock=self.clock-1
    if self.child then self.child:step() end
    self:step()
  end
end

local keys={["return"]="z",space="z",escape="x",backspace="x"}
function Relearner:keypressed(key)
  if self.child then return self.child:keypressed(key) end
  self.key=keys[key] or key
end
function Relearner:mousepressed(x,y)
  if self.child then return self.child:mousepressed(x,y) end
  self.touch={x=x/2,y=y/2}
end

-- ------- what it looks like

local function load(self)
  local cart=self.game.cart
  local art={ui=Widgets.new(cart),anims=assert(Animation.nanr(Art.member(cart,path,8))),cells={}}
  local colors=Widgets.colors(cart,"a/0/1/6",7)
  local function ink(a,b) return {color=colors[a],shadow=colors[b]} end
  art.label,art.value=ink(15,14),ink(1,2)
  art.upper=Art.screen(cart,path,1,4,0)
  function art.cell(anim,age,pal,x,y,frame)
    local f=frame and art.anims.animations[anim+1].frames[frame+1] or Animation.frame(art.anims,anim,age)
    local key=f.cell_id*4+pal
    art.cells[key]=art.cells[key] or Art.cell(cart,path,6,7,f.cell_id,5,pal)
    art.cells[key](x,y)
  end
  -- The picture looks to the right, at the moves it knows. Some never turn.
  art.turned=(Forms.personal(cart,self.record):byte(26) or 0)<128
  self.art=art
end

local function writer(ui,font)
  return function(words,x,y,ink,align)
    font:draw(words,x,y,{color=ink.color,shadow=ink.shadow,align=align})
  end,function(id,values) return ui.text:message(bank,id,values) or "" end
end

local function known(self,id)
  self.seen[id]=self.seen[id] or Rules.move(self.game.cart,id,{})
  return self.seen[id]
end

local function entry(self,write,text,move,pp,x,y)
  local art=self.art
  write(art.ui:move(move),x,y,art.label)
  write(text(25),x+16,y+16,art.value)
  write(("%2d/%d"):format(pp,move.maxPP),x+45,y+16,art.value)
end

local function drawUpper(self,g)
  local art,mon,cart=self.art,self.mon,self.game.cart
  local ui=art.ui
  local write,text=writer(ui,ui.normal)
  g.setColor(1,1,1)
  g.draw(art.upper)
  write(text(39),8,4,art.value)
  write(ui.text:message(237,mon.species),16,40,art.value)
  write(text(38,{("%3d"):format(mon.level)}),88,56,art.value,"right")
  for i,move in ipairs(mon.moves) do
    local y=8+32*i
    entry(self,write,text,move,mon.pp[move.key] or move.maxPP,152,y)
    ui:typeIcon(move.type,118,y)
  end
  g.draw(Portrait.get(cart,Portrait.of(mon),false,1,mon.female,Shiny.of(self.game.player,mon)),52,128,0,
    art.turned and -1 or 1,1,40,40)
end

local function drawLower(self,g)
  local art,hud=self.art,self.game.hud
  local ui=art.ui
  local write,text=writer(ui,ui.normal)
  local bold=writer(ui,ui.bold)
  g.setColor(1,1,1)
  self.lower:draw()
  write(text(36),8,4,art.value)
  for i=1,shown do
    local id=self.list[self.scroll+i]
    if id then
      local move=known(self,id)
      entry(self,write,text,move,move.maxPP,40,32*i)
      ui:typeIcon(move.type,6,32*i)
    end
  end
  if self.active then bold(text(35),152,172,art.label,"center") end
  bold(text(34),224,172,art.label,"center")
  if self.info then
    local move=known(self,self.info)
    write(text(22),136,32,art.label)
    write(text(23),136,48,art.label)
    write(text(24),136,64,art.label)
    ui:categoryIcon(move.category,220,32)
    write(move.power>1 and tostring(move.power) or text(33),248,48,art.value,"right")
    write(move.accuracy>0 and tostring(move.accuracy) or text(33),248,64,art.value,"right")
    write(ui.text:message(749,move.id,nil,true) or "",136,80,art.value)
  end
  local age=self.tick-(self.moved or 0)
  art.cell(self.down or (self.scroll+shown<#self.list and 0 or 2),age,2,0,168)
  art.cell(self.up or (self.scroll>0 and 4 or 6),age,2,40,168)
  if self.at==RETURN then art.cell(8,0,3,192,160,2)
  else art.cell(8,0,3,0,32*self.at,0) end
  if self.no~=nil then
    g.setColor(0,0,0,.5)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
  end
  if self.text then
    local settings=self.game.player.settings
    local frame=settings and settings[6] or 0
    local n=math.min(#self.text,floor(self.printed))
    while n>0 and n<#self.text and self.text:byte(n+1)>=128 and self.text:byte(n+1)<192 do n=n-1 end
    hud:message(self.text:sub(1,n),frame)
    if self.arrow then hud:arrow((self.tick-self.arrow)/rate,frame) end
  end
  -- The chosen button blinks.
  if self.no~=nil then
    if self.chosen and floor((self.tick-self.chosen)/2)%2==1 then hud:yesNo() else hud:yesNo(self.no) end
  end
end

local function cover(g,alpha)
  if alpha<=0 then return end
  g.setColor(0,0,0,alpha)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

function Relearner:draw()
  if self.child then return self.child:draw() end
  local g,game=love.graphics,self.game
  if not self.art then load(self) end
  if game.dualScreen then
    game:screen(1)
    drawUpper(self,g)
    cover(g,self.black)
    game:screen(2)
  end
  drawLower(self,g)
  cover(g,self.black)
end

return Relearner
