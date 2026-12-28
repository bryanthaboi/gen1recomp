-- The Pokédex: application/pokedex. The pages are in dex/. Each is a flow that
-- waits a frame at a time, as the original's steps do, and two pictures, one
-- for each screen. With one screen only one of them is shown: Select or a tap
-- on a free spot turns to the other.
local Widgets = require("src.core.game4.battle.Widgets")
local Sound = require("src.core.game4.field.Sound")
local Flow = require("src.core.game4.Flow")
local Data = require("src.core.game4.dex.Data")
local Kit = require("src.core.game4.dex.Kit")
local Entry = require("src.core.game4.dex.Entry")
local List = require("src.core.game4.dex.List")
local Language = require("src.core.game4.dex.Language")
local Dex = {move=2280,open=2281,switch=2289,start=2290}
Dex.__index = Dex
Flow.into(Dex)

function Dex.new(cart,player,onClose)
  local self=setmetatable({cart=cart,player=player,onClose=onClose,data=Data.new(cart,player),
    time=0,tick=0,bars={},dark=0,view=2,scroll=0,allKeys=true,language=Language.english},Dex)
  -- PokedexResumeState: the last page and Pokémon until the game is closed.
  local resume=Dex.resume
  if not resume or resume.player~=player then
    resume={player=player,national=player.nationalDex==true}
    Dex.resume=resume
  end
  self.resume=resume
  self.national=resume.national and player.nationalDex==true
  List.fill(self)
  self:run(function() List.cover(self) end)
  return self
end

-- The page a new Pokémon is registered on. mon is the one that was caught and
-- its own picture is shown, not the usual one.
function Dex.entry(cart,player,species,onClose,mon)
  local self=setmetatable({cart=cart,player=player,onClose=onClose,data=Data.new(cart,player),
    time=0,tick=0,bars={},dark=16,view=2,scroll=0,registering=true,species=species,mon=mon},Dex)
  self.national=player.nationalDex==true
  self:run(function() Entry.register(self) end)
  return self
end

function Dex:kit()
  if not self.art then
    self.ui=self.ui or Widgets.new(self.cart)
    self.art=Kit.new(self.cart,self.ui)
  end
  return self.art
end

function Dex:message(id,vars)
  self.words=self.words or require("src.core.game4.Dialogue").new(self.cart)
  return self.words:message(802,id,vars,true) or ""
end
function Dex:name(species,language)
  self.words=self.words or require("src.core.game4.Dialogue").new(self.cart)
  return self.words:message(Language.name(language or Language.english),species,nil,true) or ""
end

-- Shows a species in the next language it was caught in, if there is one.
function Dex:speak(species,by)
  local to=species and Language.turn(self.player,species,self.language,by) or self.language
  if to==self.language then return false end
  self.language=to
  self:effect(self.move)
  return true
end

-- On one screen Select goes through the languages of an entry before it turns
-- back to the list.
function Dex:turnLanguage()
  if not self.named or self.view~=1 then return false end
  return self:speak(List.species(self),1) and self.language~=Language.english
end

function Dex:effect(id) Sound.effect(self,id) end

-- A row of buttons slides one row a frame. Row 24 is below the screen.
function Dex:bar(name,to,from)
  self.bars[name]=self.bars[name] or {row=from or 24}
  if from then self.bars[name].row=from end
  self.bars[name].to=to
end
function Dex:settle(name)
  while self.bars[name].row~=self.bars[name].to do self:wait() end
end

function Dex:frame()
  local species=self.entries and List.species(self)
  if self.language and not (species and Language.has(self.player,species,self.language)) then
    self.language=Language.english
  end
  for _,bar in pairs(self.bars) do
    if bar.row<bar.to then bar.row=bar.row+1 elseif bar.row>bar.to then bar.row=bar.row-1 end
  end
end

function Dex:begin()
  if self.audio and not self.quiet and not self.registering then
    self.quiet=true
    if self.audio.fadeMusic then self.audio:fadeMusic(42,0) end
  end
end

function Dex:close()
  if self.audio and self.audio.fadeMusic then self.audio:fadeMusic(127,0) end
  self.closed=true
  self.onClose()
end

function Dex:page(page) self.show=page end

function Dex:draw()
  local g=love.graphics
  local kit=self:kit()
  g.setColor(1,1,1)
  local function upper()
    self.show.upper(self,kit)
    self:shade()
  end
  local function lower()
    if self.show.lower then self.show.lower(self,kit) end
    self:shade()
    -- The buttons slide away on their own while the rest goes dark.
    if self.show.buttons then self.show.buttons(self,kit) end
  end
  -- A new Pokémon is registered on the upper screen. back is what the battle
  -- had on the other one.
  if self.registering then
    if not self:dual() then return lower() end
    self.game:screen(1)
    lower()
    self.game:screen(2)
    if self.back then g.draw(self.back) else g.clear(0,0,0) end
    return
  end
  if self:dual() then
    self.game:screen(1)
    upper()
    self.game:screen(2)
    lower()
  elseif self.view==1 then upper() else lower() end
end

return Dex
