-- The summary as it opens to forget a move (pokemon_summary.c, mode 2): for
-- the Move Deleter, and to make room for a new one. The moves are on the lower
-- screen and the Pokémon is on the upper. It runs as a coroutine that yields
-- once per 30 Hz update.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Identity = require("src.core.game4.Identity")
local Inventory = require("src.core.game4.Inventory")
local Portrait = require("src.core.game4.battle.Portrait")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Shiny = require("src.core.game4.battle.Shiny")
local Sound = require("src.core.game4.field.Sound")
local TileMap = require("src.core.game4.TileMap")
local Widgets = require("src.core.game4.battle.Widgets")
local Forget = {}
Forget.__index = Forget

local path, icons, rate = "a/1/6/2", "a/0/3/9", 30
local yield, floor = coroutine.yield, math.floor
local NEW, CANCEL = 5, 6 -- what a slot can be, besides 1 to 4

local function wait(ticks) for _=1,ticks do yield() end end

-- BeginAppScreenFade: both screens, in six steps.
local function fade(self,out)
  for i=1,6 do
    self.black=out and i/6 or 1-i/6
    yield()
  end
end

local function flash(self,x,y,w,h)
  self.lower:bank(1,x,y,w,h)
  wait(5)
  self.lower:bank(0,x,y,w,h)
  wait(2)
end

-- The move info goes away for the refusal of an HM move.
local function show(self,slot,refused)
  self.slot,self.refused=slot,refused
end

local function confirming(self,on)
  self.confirm=on
  local lower=self.lower
  if on then lower:copy(69,0,0,17,6,0,18)
  elseif self.newMove then lower:copy(70,0,0,17,6,0,18)
  else lower:fill(0x3006,0,18,17,6) end
end

local function step(self,by)
  local last=self.newMove and NEW or 4
  local slot=self.slot
  repeat slot=(slot-1+by)%last+1 until self.mon.moves[slot] or slot==NEW or slot==self.slot
  if slot==self.slot then return end
  Sound.effect(self.game,Sound.select)
  show(self,slot)
end

-- An HM move stays, unless it is the Move Deleter who asks.
local function choose(self,slot)
  Sound.effect(self.game,Sound.prompt)
  if self.newMove and Inventory.locked(self.mon.moves[slot].id) then return show(self,slot,true) end
  show(self,slot)
  confirming(self,true)
end

local function touched(self)
  local t=self.touch
  if not t then return end
  if t.x>=8 and t.x<128 then
    if t.y>=8 and t.y<136 then return floor((t.y-8)/32)+1 end
    if t.y>=152 and t.y<184 then return NEW end
  elseif t.x>=190 and t.x<250 and t.y>=165 and t.y<189 then return CANCEL end
end

-- Returns whether the screen is done, with self.result set.
local function answer(self)
  local key,at=self.key,touched(self)
  if key=="z" or not key and at==NEW then
    Sound.effect(self.game,Sound.prompt)
    self.result=self.slot
    flash(self,1,19,15,4)
    return true
  elseif key=="x" or not key and at==CANCEL then
    Sound.effect(self.game,Sound.cancel)
    confirming(self,false)
    flash(self,23,20,9,4)
  end
end

local function pick(self)
  local key,at=self.key,touched(self)
  if key=="up" or key=="down" then step(self,key=="up" and -1 or 1)
  elseif key=="z" then
    if self.slot~=NEW then return choose(self,self.slot) end
    Sound.effect(self.game,Sound.prompt)
    return true
  elseif key=="x" or not key and at==CANCEL then
    Sound.effect(self.game,Sound.cancel)
    flash(self,23,20,9,4)
    return true
  elseif not key and at==NEW and self.newMove then
    Sound.effect(self.game,Sound.prompt)
    show(self,NEW)
  elseif not key and at and self.mon.moves[at] then choose(self,at) end
end

local function run(self)
  fade(self)
  self.greeted=self.tick
  self.cryAt=self.tick+floor(Portrait.timing(self.game.cart,self.mon.species,false).cryDelay*rate)
  local done
  repeat
    self.key,self.touch=nil,nil
    yield()
    if self.confirm then done=answer(self) else done=pick(self) end
  until done
  fade(self,true)
end

-- move is the one to learn, or nil. done gets the slot to clear, 1 to 4, or
-- nothing.
function Forget.new(game,record,move,done)
  local cart=game.cart
  local self=setmetatable({game=game,record=record,mon=Roster.mon(cart,record),done=done,
    newMove=move and Rules.move(cart,move,{}),slot=1,tick=0,clock=0,black=1},Forget)
  self.lower=TileMap.new(cart,path,18,1,0)
  confirming(self,false)
  self.thread=coroutine.create(run)
  return self
end

function Forget:step()
  if not self.thread then return end
  self.tick=self.tick+1
  if self.tick==self.cryAt then Sound.cry(self.game,self.mon) end
  local ok,problem=coroutine.resume(self.thread,self)
  if not ok then error(debug.traceback(self.thread,problem),0) end
  if coroutine.status(self.thread)=="dead" then
    self.thread=nil
    self.done(self.result)
  end
end

function Forget:update(dt)
  self.clock=self.clock+dt*rate
  while self.thread and self.clock>=1-1e-6 do
    self.clock=self.clock-1
    self:step()
  end
end

local keys={["return"]="z",space="z",escape="x",backspace="x"}
function Forget:keypressed(key) self.key=keys[key] or key end
function Forget:mousepressed(x,y) self.touch={x=x/2,y=y/2} end

-- ------- what it looks like

local stats={"attack","defense","specialAttack","specialDefense","speed"}
-- The five that a nature can touch, as its number counts them.
local natural={"attack","defense","speed","specialAttack","specialDefense"}
local ballColors={[0]=2,0,2,2,0,1,1,1,1,2,2,2,2,3,3,2,0,4,5,6,7,8,9,10,11,0,0,0}
local marks={52,56,55,57,53,54}

local function load(self)
  local cart=self.game.cart
  local art={ui=Widgets.new(cart),anims=assert(Animation.nanr(Art.member(cart,path,62)))}
  local colors=Widgets.colors(cart,path,0)
  local function ink(a,b) return {color=colors[208+a],shadow=colors[208+b]} end
  art.label,art.value,art.down,art.up=ink(14,15),ink(1,2),ink(14,8),ink(14,7)
  art.gender={[0]=ink(3,4),ink(5,6)}
  art.upper=Art.screen(cart,path,2,19,0)
  art.info=Art.screen(cart,path,20,21,0,{width=512,height=192,blocks=true})
  art.cursor={}
  for _,a in ipairs({0,1,2}) do
    art.cursor[a]=Art.cell(cart,path,64,63,Animation.frame(art.anims,a,0).cell_id,61,2)
  end
  local ball=self.record.ball or 4
  if ball>=492 then ball=ball-475 end
  local head=Animation.nanr(Art.member(cart,icons,47))
  art.ball=Art.cell(cart,path,ball<=24 and 24+ball or 25,Art.member(cart,icons,48),
    Animation.frame(head,0,0).cell_id,49+(ballColors[ball] or 0),0)
  art.marks={}
  for i,id in ipairs(marks) do
    art.marks[i]=Art.cell(cart,icons,id,51,0,Art.member(cart,path,61),0)
  end
  if Shiny.of(self.game.player,self.mon) then
    art.star=Art.cell(cart,icons,58,51,0,Art.member(cart,path,61),2)
  end
  local band=self.mon.hp*48/self.mon.maxHp
  art.hp={}
  local pixels=math.max(self.mon.hp>0 and 1 or 0,floor(band))
  local base=pixels>24 and 0x97 or pixels>9 and 0xb7 or 0xd7
  for i=0,5 do
    art.hp[i]=Art.tiles(cart,path,2,0,1,1,{palette=15,opaque=true,
      first=base+math.max(0,math.min(8,pixels-8*i))})
  end
  self.art=art
end

local function drawUpper(self,g)
  local art,mon=self.art,self.mon
  local ui=art.ui
  local font=ui.normal
  local function text(id,x,y,ink,align)
    font:draw(ui.text:message(302,id) or "",x,y,{color=ink.color,shadow=ink.shadow,align=align})
  end
  local function value(words,x,y,align)
    font:draw(words,x,y,{color=art.value.color,shadow=art.value.shadow,align=align})
  end
  g.setColor(1,1,1)
  g.draw(art.upper)
  for i=0,5 do g.draw(art.hp[i],80+8*i,40) end
  text(109,160,8,art.label)
  font:draw(ui:species(mon),176,32,{color=art.label.color,shadow=art.label.shadow})
  local gender=Widgets.gender(mon)
  if gender then text(1+gender,248,32,art.gender[gender],"right") end
  for i=0,1 do g.draw(ui.numbers,ui.digits[11+i],160+8*i,53) end
  value(tostring(mon.level),176,48)
  text(4,160,160,art.label)
  value(self.record.item and self.record.item>0 and Inventory.name(self.game.cart,self.record.item)
    or ui.text:message(302,6),160,176)
  text(110,40,24,art.label)
  local nature=Identity.nature(self.record) or 0
  local up,down=natural[floor(nature/5)+1],natural[nature%5+1]
  for i,key in ipairs(stats) do
    local ink=up~=down and (key==up and art.up or key==down and art.down) or art.label
    text(110+i,24,32+16*i,ink)
    value(tostring(mon[key]),128,32+16*i,"right")
  end
  local slash=floor(font:width("/")/2)
  value(tostring(mon.hp),116-slash,24,"right")
  value("/"..mon.maxHp,116-slash,24)
  text(116,3,136,art.label)
  value(ui.text:message(720,mon.ability) or "",72,136)
  value(ui.text:message(722,mon.ability,nil,true) or "",3,152)
  art.ball(168,39)
  ui:status(mon,216,50)
  for i,mark in ipairs(art.marks) do mark(192+8*i,150) end
  if art.star then art.star(252,72) end
  local pose=self.greeted and Portrait.pose(self.game.cart,mon.species,false,(self.tick-self.greeted)/rate)
    or {frame=1,x=0,y=0,sx=1,sy=1,rotation=0}
  g.draw(Portrait.get(self.game.cart,Portrait.of(mon),false,pose,mon.female,Shiny.of(self.game.player,mon)),
    floor(208+pose.x+.5),floor(104+pose.y+.5),pose.rotation,pose.sx,pose.sy,40,40)
end

local function drawLower(self,g)
  local art,mon=self.art,self.mon
  local ui=art.ui
  local font=ui.normal
  local function write(words,x,y,ink,align,bold)
    (bold and ui.bold or font):draw(words,x,y,{color=ink.color,shadow=ink.shadow,align=align})
  end
  local function text(id,x,y,ink,align,bold) write(ui.text:message(302,id,nil,true) or "",x,y,ink,align,bold) end
  g.setColor(1,1,1)
  self.lower:draw()
  g.draw(art.info,-128,0)
  ui:icon(mon,144,0,self.tick/rate)
  ui:typeIcon(mon.primary,184,16)
  if mon.secondary~=mon.primary then ui:typeIcon(mon.secondary,218,16) end
  local function row(move,y)
    write(ui:move(move),41,y+2,art.value)
    text(135,56,y+16,art.value)
    local pp=mon.pp[move.key]
    if move==self.newMove or not pp then pp=move.maxPP end
    write(pp.."/"..move.maxPP,100,y+16,art.value,"center")
    ui:typeIcon(move.type,8,y)
  end
  for i=1,4 do
    local move,y=mon.moves[i],32*i-24
    if move then row(move,y)
    else
      write(ui.text:message(750,0) or "",41,y+2,art.value)
      text(153,100,y+16,art.value,"center")
    end
  end
  if self.confirm then text(193,68,160,art.label,"center",true)
  elseif self.newMove then row(self.newMove,152) end
  text(146,220,168,art.label,"center",true)
  if self.refused then text(156,136,80,art.value)
  else
    local move=self.slot==NEW and self.newMove or mon.moves[self.slot]
    if move then
      ui:categoryIcon(move.category,216,32)
      write(move.power>1 and tostring(move.power) or ui.text:message(302,154),240,48,art.value,"right")
      write(move.accuracy>0 and tostring(move.accuracy) or ui.text:message(302,154),240,64,art.value,"right")
      write(ui.text:message(749,move.id,nil,true) or "",136,80,art.value)
    end
  end
  text(149,144,32,art.label)
  text(147,144,48,art.label)
  text(148,144,64,art.label)
  art.cursor[self.confirm and 1 or 0](68,self.slot==NEW and 168 or 32*self.slot-8)
  if self.confirm then art.cursor[0](68,168) end
end

local function cover(g,alpha)
  if alpha<=0 then return end
  g.setColor(0,0,0,alpha)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

function Forget:draw()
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

return Forget
