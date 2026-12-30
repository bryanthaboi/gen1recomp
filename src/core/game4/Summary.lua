-- The summary of a Pokémon in the party or in a Box (pokemon_summary.c): what
-- it is and its Trainer Memo, its moves and stats, and its Ribbons. The first
-- of the two screens has the picture and the Pokémon's past, the touch screen
-- the rest. See Flow.lua for playing with one screen.
local Widgets = require("src.core.game4.battle.Widgets")
local Portrait = require("src.core.game4.battle.Portrait")
local Roster = require("src.core.game4.battle.Roster")
local Shiny = require("src.core.game4.battle.Shiny")
local Sound = require("src.core.game4.field.Sound")
local Dialogue = require("src.core.game4.Dialogue")
local Flow = require("src.core.game4.Flow")
local Kit = require("src.core.game4.dex.Kit")
local Page = require("src.core.game4.summary.Page")
local Ribbons = require("src.core.game4.summary.Ribbons")
local Summary = {}
Summary.__index = Summary
Flow.into(Summary)
local select,decide,turn,open = 1500,1501,1505,1691
local floor = math.floor

-- records are those that can be shown, slot the first one. opts.boxed is for a
-- Box, where slots can be empty and count says how many there are. onClose
-- gets the slot that was shown last. opts.fixed is for lent ones, whose moves
-- can't be switched and whose ribbons aren't there. With opts.still
-- only the moves stay as they are.
function Summary.new(cart,player,records,slot,onClose,opts)
  opts=opts or {}
  local self=setmetatable({cart=cart,player=player,records=records,slot=slot,onClose=onClose,
    boxed=opts.boxed,fixed=opts.fixed,still=opts.still or opts.fixed,count=opts.count or #records,words=Dialogue.new(cart),
    page=0,time=0,tick=0,dark=16,view=2,move=1,ribbon=0,row=0},Summary)
  self:read()
  self:run(function() Summary.main(self) end)
  return self
end

function Summary:read()
  self.record=self.records[self.slot]
  self.mon=Roster.mon(self.cart,self.record)
  self.shiny=not self.mon.egg and Shiny.of(self.player,self.record)
  self.ribbons=self.mon.egg and {} or Ribbons.of(self.record)
  self.ribbon,self.row,self.switch=0,0,nil
end

function Summary:message(id,vars) return self.words:message(302,id,vars) or "" end
local Species = require("src.core.game4.Species")
function Summary:johto(species)
  if Species.added(species) then return 0 end
  local low,high=self.cart:member("a/1/3/8",0):byte(species*2+1,species*2+2)
  return low+high*256
end

function Summary:kit()
  if not self.art then
    self.ui=self.ui or Widgets.new(self.cart)
    self.art=Kit.new(self.cart,self.ui,"a/1/6/2",Page.sets)
  end
  return self.art
end

-- The picture begins to move, and its cry comes a little later.
function Summary:arrive()
  self.shownAt=self.tick
  if self.mon.egg then self.cryAt=nil
  else self.cryAt=self.tick+floor(Portrait.timing(self.cart,self.mon.species,false).cryDelay*30+.5) end
end

function Summary:frame()
  if self.cryAt and self.tick>=self.cryAt then
    self.cryAt=nil
    Sound.cry(self,self.mon,nil,127)
  end
end

-- The next one that way. An Egg has only the first page.
function Summary:next(way)
  local at=self.slot+way
  while at>=1 and at<=self.count do
    local record=self.records[at]
    if record and (not record.egg or self.page==0) then return at end
    at=at+way
  end
end

local function show(self,slot)
  self.slot=slot
  self:read()
  self:arrive()
  self:wait()
end

local function change(self,way)
  local to=self:next(way)
  if to then show(self,to) end
end

local function to(self,page)
  Sound.effect(self,turn)
  if page~=self.page then self.page,self.switch,self.ribbon,self.row=page,nil,0,0 end
end

-- PokemonSummary_FlashButton: columns and rows of the button.
local function flash(self,x,y,w,h,list)
  self.lit={x,y,w,h,list=list}
  self:wait(4)
  self.lit=nil
  self:wait(2)
end
local function back(self)
  Sound.effect(self,Sound.cancel)
  flash(self,23,20,9,4)
end

local moves={{8,39,8,127},{40,71,8,127},{72,103,8,127},{104,135,8,127}}
local cancel,swap={{165,188,190,249}},{{136,151,8,87}}
local function step(self,way)
  local at=self.move
  repeat at=(at-1+way)%4+1 until self.mon.moves[at]
  if at~=self.move then
    self.move=at
    Sound.effect(self,select)
  end
end

local function exchange(self)
  local a,b=self.move,self.swap
  local mon,record=self.mon,self.record
  if not record.moves then
    record.moves={}
    for i,move in ipairs(mon.moves) do record.moves[i]=move.id end
  end
  mon.moves[a],mon.moves[b]=mon.moves[b],mon.moves[a]
  record.moves[a],record.moves[b]=record.moves[b],record.moves[a]
  self.modified=true
end

-- The move that takes the place of the chosen one.
local function pickOther(self)
  self.switch,self.swap=false,self.move
  while true do
    local key,x,y=self:poll()
    local move=x and Flow.hit(moves,x,y)
    if self.again then key=nil end
    if key=="up" or key=="down" then step(self,key=="up" and -1 or 1)
    elseif key=="x" or x and not move and Flow.hit(cancel,x,y) then
      Sound.effect(self,Sound.cancel)
      self.switch,self.swap=true,nil
      return flash(self,23,20,9,4)
    elseif key=="z" or move and self.mon.moves[move] then
      if move and move~=self.swap then self.move=move end
      if (move or self.move)~=self.swap then
        Sound.effect(self,decide)
        exchange(self)
      else Sound.effect(self,select) end
      self.switch,self.swap=true,nil
      return
    elseif x and not move then self:missed() end
  end
end

local function moveInfo(self,first)
  Sound.effect(self,open)
  self.move=first
  self.info,self.panel="moving",{0,0}
  self:wait()
  for _=1,2 do
    self.panel[1]=self.panel[1]+64
    self:wait()
  end
  self:wait()
  self.info,self.switch="shown",not self.still or nil
  while true do
    local key,x,y=self:poll()
    local move=x and Flow.hit(moves,x,y)
    if self.again then key=nil end
    if key=="up" or key=="down" then step(self,key=="up" and -1 or 1)
    elseif not self.still and (key=="z" or x and Flow.hit(swap,x,y)) then
      Sound.effect(self,decide)
      flash(self,1,17,10,2)
      pickOther(self)
    elseif key=="x" or x and Flow.hit(cancel,x,y) then
      self.switch=self.switch and false
      back(self)
      break
    elseif move then
      if self.mon.moves[move] then
        self.move=move
        Sound.effect(self,select)
      end
    elseif x then self:missed() end
  end
  self.info="moving"
  self:wait()
  self.panel[1]=64
  self:wait()
  self.panel=nil
  self:wait()
  self.info=nil
end

local ribbonBoxes={{8,39,16,47},{8,39,48,79},{8,39,80,112},{48,79,16,47},{48,79,48,79},{48,79,80,112},
  {88,119,16,47},{88,119,48,79},{88,119,80,112},{12,51,116,139},{76,115,116,139},{176,191,208,255}}

-- PokemonSummary_MoveRibbonCursor. A row that is left upwards or downwards
-- leads to the page before or after.
local function aim(self,dx,dy)
  local at,row=self.ribbon,self.row
  local more=(row+1)*9<#self.ribbons
  if dx==1 and at%3<2 then at=at+1 elseif dx==-1 and at%3>0 then at=at-1
  elseif dy==1 then
    if at<6 then at=at+3 elseif more then row,at=row+1,at%3 end
  elseif dy==-1 then
    if at>2 then at=at-3 elseif row>0 then row,at=row-1,at%3+6 end
  end
  if at~=self.ribbon or row~=self.row then Sound.effect(self,select) end
  self.ribbon,self.row=at,row
end

local function arrow(self,way)
  Sound.effect(self,select)
  self.pressed,self.pressedAt=way,self.tick
  self:wait(self:kit():length("picked",way<0 and 2 or 3))
  self.pressed,self.row=nil,self.row+way
end

local function ribbonList(self,first)
  Sound.effect(self,decide)
  self.ribbon,self.row=first,0
  self.listing,self.panel="moving",{0,0}
  self:wait()
  for _=1,2 do
    self.panel[2]=self.panel[2]+36
    self:wait()
  end
  self:wait()
  self.listing="shown"
  while true do
    local key,x,y=self:poll()
    local hit=x and Flow.hit(ribbonBoxes,x,y)
    if key=="left" or key=="right" then aim(self,key=="left" and -1 or 1,0)
    elseif key=="up" or key=="down" then aim(self,0,key=="up" and -1 or 1)
    elseif key=="z" or key=="x" or hit==12 then
      Sound.effect(self,Sound.cancel)
      flash(self,26,29,6,4,true)
      break
    elseif hit==10 then if self.row>0 then arrow(self,-1) end
    elseif hit==11 then if (self.row+1)*9<#self.ribbons then arrow(self,1) end
    elseif hit then
      if hit-1~=self.ribbon then
        self.ribbon=hit-1
        Sound.effect(self,select)
      end
    elseif x then self:missed() end
  end
  self.ribbon,self.row,self.listing=0,0,"moving"
  self:wait()
  self.panel[2]=36
  self:wait()
  self.panel=nil
  self:wait()
  self.listing=nil
end

local tabs={{165,191,2,45},{165,191,48,96},{165,191,99,140},{165,191,189,250},
  {38,66,165,203},{46,74,205,243},{70,98,165,203},{78,106,205,243},{102,130,165,203},{110,138,205,243}}
local ways={{40,63,192,239},{104,127,192,239}}

-- True when the summary is to be closed.
local function touched(self,x,y)
  local move=self.page==1 and Flow.hit(moves,x,y)
  if move and self.mon.moves[move] then return moveInfo(self,move) end
  local ribbon=self.page==2 and Flow.hit(ribbonBoxes,x,y)
  if ribbon and ribbon<=9 and ribbon<=#self.ribbons then return ribbonList(self,ribbon-1) end
  local way=self.boxed and Flow.hit(ways,x,y)
  if way then
    local side=way==1 and -1 or 1
    if self:next(side) then
      Sound.effect(self,decide)
      flash(self,24,way==1 and 5 or 13,6,3)
      change(self,side)
    end
    return
  end
  local tab=Flow.hit(tabs,x,y)
  if not tab or tab>4 and self.boxed then return self:missed() end
  if tab==4 then
    back(self)
    return true
  elseif tab<4 then
    if tab==1 or not self.mon.egg and not (tab==3 and self.fixed) then to(self,tab-1) end
  elseif tab-4~=self.slot then
    local record=self.records[tab-4]
    if record and (not record.egg or self.page==0) then show(self,tab-4) end
  end
end

function Summary.main(self)
  self:fade(0,3)
  self:arrive()
  while true do
    local key,x,y=self:poll()
    if x then if touched(self,x,y) then break end
    elseif key=="left" or key=="right" then
      if not self.mon.egg then to(self,(self.page+(key=="left" and -1 or 1))%(self.fixed and 2 or 3)) end
    elseif key=="up" or key=="down" then change(self,key=="up" and -1 or 1)
    elseif key=="x" or key=="escape" then
      back(self)
      break
    elseif key=="z" then
      if self.page==1 then moveInfo(self,1)
      elseif self.page==2 and #self.ribbons>0 then ribbonList(self,0) end
    end
  end
  self:fade(16,3)
  self.closed=true
  self.onClose(self.slot,self.modified)
end

function Summary:draw()
  local kit=self:kit()
  love.graphics.setColor(1,1,1)
  local function half(name)
    Page[name](self,kit)
    self:shade()
  end
  if self:dual() then
    self.game:screen(1)
    half("upper")
    self.game:screen(2)
    half("lower")
  else half(self.view==1 and "upper" or "lower") end
end

return Summary
