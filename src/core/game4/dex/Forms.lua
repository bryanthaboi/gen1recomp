-- The forms or sexes seen of a Pokémon, from both sides, and two of them
-- beside each other.
local Rows = require("src.core.game4.dex.Rows")
local Sound = require("src.core.game4.field.Sound")
local Forms = {}

local function nameOf(self,index)
  local entry=self.forms[index+1]
  return self:message(entry.name,{self:name(self.species)})
end
local function picture(self,kit,index,back,x)
  local entry=self.forms[index+1]
  local lift=back and kit:lift(self.species,entry.form,entry.female) or 0
  love.graphics.draw(kit:picture(self.species,entry.form,back,entry.female,nil,nil,self.player.spinda),x-40,80+lift)
end
local function icon(self,kit,index,x,y) kit:icon(self.species,self.forms[index+1].form,x-16,y-16) end

function Forms.setup(self)
  self.forms=self.data:forms(self.species)
  self.rows=Rows.new(#self.forms,64,28)
  self.compare=nil
end

local page={}
Forms.page=page
function page.lower(self,kit)
  local g=love.graphics
  local rows,alone=self.rows,#self.forms==1
  kit:back(2)
  g.draw(kit:layer(93,96,2))
  for i=-3,3 do
    local index=rows.at+i
    if index>=0 and index<rows.count then
      local y=56+24*i+rows.shift
      kit:print(nameOf(self,index),64,y+4,2,1,15,12,nil,4)
      icon(self,kit,index,48,y+6)
    end
  end
  local lit=self.lit and self.lit[1]=="compare"
  g.draw(kit:layer(93,95,2,{key=tostring(lit)..tostring(alone),at=function(col,row,entry)
    if alone and col>=16 and row>=16 and row<20 then return kit:map(100)[(row-16)*16+col-16] end
    if lit and col>=17 and row>=17 and row<19 then return entry%4096+11*4096 end
  end}))
  if not alone then kit:print(self:message(168),168,140,2,1,15,12,nil,4) end
  rows:draw(self,kit)
end
function page.upper(self,kit)
  kit:back(18)
  love.graphics.draw(kit:layer(94,97,18))
  -- The pictures change once the list has come to rest.
  local at=self.rows.moving and self.shown or self.rows.at
  self.shown=at
  picture(self,kit,at,false,64)
  picture(self,kit,at,true,192)
  kit:print(self:message(170),16,0,18,2,2,1,nil,4)
  kit:print(self:message(167,{self:name(self.species)}),104,40,18,1,2,1,"right")
  kit:print(nameOf(self,at),164,40,18,1,2,1,"center")
end

local pair={}
function pair.lower(self,kit)
  local g=love.graphics
  local c=self.compare
  kit:back(2)
  local lit=self.lit and self.lit[1]=="pair" and self.lit[2]
  g.draw(kit:layer(93,98,2,{key=lit,at=lit and function(col,row,entry)
    if row>=20 and row<23 and (lit==1 and col>=1 and col<15 or lit==16 and col>=16 and col<31) then
      return entry%4096+11*4096
    end
  end}))
  kit:print(self:message(170),128,16,2,1,5,9,"center")
  kit:print(nameOf(self,self.rows.at),64,96,2,1,5,9,"center")
  kit:print(nameOf(self,c.other),192,96,2,1,5,9,"center")
  kit:print(self:message(171),72,164,2,1,15,12,"center",4)
  kit:print(self:message(172),192,164,2,1,15,12,"center",4)
  icon(self,kit,self.rows.at,64,80)
  icon(self,kit,c.other,192,80)
  if #self.forms>=3 then
    for x=64,192,128 do
      kit:sprite("main",64,x,56,{tick=self.tick})
      kit:sprite("main",65,x,128,{tick=self.tick})
    end
    kit:sprite("main",66,c.side==0 and 64 or 192,88)
  end
end
function pair.upper(self,kit)
  local c=self.compare
  kit:back(18)
  love.graphics.draw(kit:layer(94,99,18))
  picture(self,kit,self.rows.at,c.back,64)
  picture(self,kit,c.other,c.back,192)
  kit:print(self:message(170),16,0,18,2,2,1,nil,4)
  kit:print(self:message(169,{self:name(self.species)}),128,40,18,1,2,1,"center")
end

-- To the next form, leaving out the one on the other side.
local function skipping(self,at,other,by)
  repeat at=(at+by)%#self.forms until at~=other
  return at
end

local pairBoxes={{48,63,56,71},{120,136,56,71},{48,63,184,199},{120,136,184,199},{160,183,8,119},{160,183,128,255},
  {67,116,2,114},{67,116,130,253}}
local function compare(self)
  self.cursorOff=true
  self:bar("tabs",24)
  self:fade(16)
  self:settle("tabs")
  local c={side=0,other=self.rows.at==0 and 1 or 0}
  self.compare=c
  self:page(pair)
  self:fade(0)
  while true do
    local key,x,y=self:poll()
    local box=x and self.hit(pairBoxes,x,y)
    if x and not box then self:missed() end
    if key=="up" then box=c.side==0 and 1 or 3 elseif key=="down" then box=c.side==0 and 2 or 4
    elseif key=="left" then box=7 elseif key=="right" then box=8
    elseif key=="c" then box=5 elseif key=="z" or key=="x" then box=6 end
    local sound=x and self.open or self.move
    if box and box<=4 and #self.forms>=3 then
      local by=box%2==1 and -1 or 1
      c.side=box<=2 and 0 or 1
      if c.side==0 then self.rows.at=skipping(self,self.rows.at,c.other,by)
      else c.other=skipping(self,c.other,self.rows.at,by) end
      self:effect(sound)
    elseif box==5 then
      self:effect(self.open)
      c.back=not c.back
      self:light("pair",1,14)
    elseif box==6 then
      self:effect(Sound.cancel)
      self:light("pair",16,15)
      break
    elseif box and box>=7 and #self.forms>=3 and c.side~=box-7 then
      c.side=box-7
      self:effect(sound)
    end
  end
  self:fade(16)
  self:page(page)
  self:bar("tabs",20)
  self:fade(0)
  self:settle("tabs")
  self.cursorOff=nil
end

local boxes={{8,23,34,213},{32,47,34,213},{104,119,34,213},{80,95,34,213},{134,154,134,255}}
function Forms.input(self,key,x,y)
  local rows=self.rows
  if x then
    if rows:press(self,x,y) then rows.y=nil;return end
    local box=self.hit(boxes,x,y)
    if not box then return self:missed() end
    if box<=4 then return rows:step(self,({-2,-1,2,1})[box],true) end
    key="z"
  end
  if key=="up" or key=="down" then rows:step(self,key=="up" and -1 or 1)
  elseif key=="left" then return self.data:caught(self.species) and 2 or 1
  elseif key=="right" then return 4
  elseif key=="z" and #self.forms>1 then
    self:effect(self.open)
    self:light("compare",17,15)
    compare(self)
  end
end

return Forms
