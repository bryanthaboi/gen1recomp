-- One Pokémon's entry, as on the upper screen of the list and when a new
-- Pokémon is registered.
local Language = require("src.core.game4.dex.Language")
local Forms = require("src.core.game4.Forms")
local Shiny = require("src.core.game4.battle.Shiny")
local Sound = require("src.core.game4.field.Sound")
local Entry = {}

-- Which picture a species has in the Pokédex: the form and sex seen first.
function Entry.picture(self,kit,species)
  local form,female=self.data:first(species)
  if species==172 then form,female=form==2 and 1 or 0,form>0 end
  return kit:picture(species,form,false,female,nil,nil,self.player.spinda)
end

function Entry.cry(self,species) Sound.cry(self,species,"plain") end

-- pal is the palette file, 18, and mon the Pokémon just caught, if any. In
-- another language the lower half has its number, name and category there in
-- the place of the measures.
function Entry.text(self,kit,species,caught,language)
  language=language or Language.english
  local text=kit.text
  local n=self.data:number(self.national,species)
  kit:print(self:message(9,{("%03d"):format(n)}),121,24,18,0,2,1,nil,4)
  kit:print(self:name(species),152,24,18,0,2,1,nil,4)
  -- Without having caught it there are only question marks.
  local known=caught and species or 0
  kit:print(text:message(816,known,nil,true),244,40,18,0,2,1,"right",4)
  if language~=Language.english then
    kit:print(self:message(122+language),184,64,18,1,2,1,"center")
    kit:print(self:message(9,{("%03d"):format(n)}),128,88,18,1,2,1)
    kit:print(self:name(species,language),160,88,18,1,2,1)
    kit:print(text:message(Language.category(language),known,nil,true) or "",244,104,18,1,2,1,"right")
  else Entry.measures(self,kit,known) end
  if not caught then return end
  local lines,wide=text:message(Language.words(language,self.cart),species,nil,true) or "",0
  for line in (lines.."\n"):gmatch("(.-)\n") do wide=math.max(wide,kit.ui.normal:width(line)) end
  kit:print(lines,16+math.floor((224-wide)/2),136,18,1,2,1)
end

function Entry.measures(self,kit,known)
  local text=kit.text
  kit:print(self:message(10),164,88,18,1,2,1,"center") -- src/application/pokedex/pokedex_windows.c:97
  kit:print(self:message(11),164,104,18,1,2,1,"center")
  local bank=self.data.origin and 814 or 815
  kit:print(text:message(bank,known,nil,true),188,88,18,1,2,1)
  kit:print(text:message(bank-2,known,nil,true),188,104,18,1,2,1)
end

-- A small flag for each language a species was caught in, from the right. The
-- one that is shown has its colors.
function Entry.flags(self,kit,species)
  if not Language.any(self.player) then return end
  local shown=0
  for _,flag in ipairs({0,5,4,3,2,1}) do
    if Language.has(self.player,species,flag) then
      kit:sprite("language",flag==self.language and flag or flag+6,124+24*(5-shown),8)
      shown=shown+1
    end
  end
end

function Entry.marks(self,kit,species,language)
  kit:sprite("mark",0,112,32)
  if language and language~=Language.english then return end
  local form=self.data:first(species)
  local kinds=Forms.personal(self.cart,{species=species,form=form})
  local one,two=kinds:byte(7),kinds:byte(8)
  kit:typeIcon(one,168,72)
  if two~=one and two~=0 then kit:typeIcon(two,217,72) end
  if not (species==487 and form==1) then kit:footprint(species,120,80) end
end

-- The upper screen of the list. species is nil on an empty slot.
function Entry.draw(self,kit,species,beyond)
  local g=love.graphics
  local caught=species and self.data:caught(species)
  if beyond then
    g.draw(kit:layer(19,22,18))
  else
    g.draw(kit:layer(19,self.language==Language.english and 20 or 21,18))
    if species then Entry.text(self,kit,species,caught,self.language) end
  end
  kit:print(self:message(8),16,0,18,2,2,1,nil,4)
  if species then
    g.draw(Entry.picture(self,kit,species),8,32)
    if caught then Entry.marks(self,kit,species,self.language) end
    Entry.flags(self,kit,species)
  elseif not beyond then kit:sprite("frame",0,48,72) end
end

-- PokedexEntryPopup: two lights at the top blink. Once the cry is over, A or a
-- tap sends the picture to the middle while the rest goes dark.
local page={}
function page.lower(self,kit)
  local g=love.graphics
  local blink=self.tick%32>=16
  g.draw(kit:layer(19,20,18,{key=blink and "lit",at=blink and function(_,row,entry)
    if row<2 then return entry%4096+7*4096 end
  end}))
  kit:print(self:message(144),128,0,18,2,2,1,"center",4)
  Entry.text(self,kit,self.species,true)
  Entry.marks(self,kit,self.species)
end
function page.buttons(self,kit)
  local mon=self.mon
  local picture=mon and kit:picture(self.species,mon.form,false,mon.gender==1,Shiny.of(self.player,mon),nil,mon.pid)
    or Entry.picture(self,kit,self.species)
  local light=self.away and 1 or 1-self.dark/16
  love.graphics.setColor(light,light,light)
  love.graphics.draw(picture,8+(self.away or 0),32)
  love.graphics.setColor(1,1,1)
end

local function crying(self) return self.audio and self.audio.cryPlaying and self.audio:cryPlaying() end

function Entry.register(self)
  self:page(page)
  self:fade(0,1)
  if not crying(self) then Sound.cry(self,self.species) end
  while crying(self) do self:wait() end
  while true do
    local key,x=self:poll()
    if x then self:effect(Sound.select) end
    if key=="z" or x then break end
  end
  self:wait(20,function(i)
    self.away,self.dark=4*i,math.min(16,i)
  end)
  self:close()
end

return Entry
