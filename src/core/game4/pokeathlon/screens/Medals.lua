-- The species with medals, thirty to a page, and the medals of the one that
-- is chosen (pokeathlon_medals.c).
local Forms=require("src.core.game4.Forms")
local Portrait=require("src.core.game4.battle.Portrait")
local Records=require("src.core.game4.pokeathlon.Records")
local Save=require("src.core.game4.pokeathlon.Save")
local Species=require("src.core.game4.Species")
local floor=math.floor
local g=love and love.graphics
local Medals={}
Medals.__index=Medals
local back,size=30,30
local places={{104,48},{120,80},{128,112},{120,144},{104,176}}
local names={{15,5},{17,9},{18,13},{17,17},{15,21}}

function Medals.new(ui)
  local p=ui.player
  local self=setmetatable({ui=ui,species={},page=0,cursor=0,above=0,scroll=nil},Medals)
  for n=1,Species.MAX do if Species.known(n) and Save.medals(p,n)>0 then self.species[#self.species+1]=n end end
  self.pages=math.max(1,math.ceil(#self.species/size))
  return Records.screen(self)
end

function Medals:chosen() return self.cursor<back and self.species[self.page*size+self.cursor+1] or nil end

function Medals:move(to,touch)
  if to==self.cursor and self.touched==touch then return end
  self.cursor,self.touched=to,touch
  self.ui:effect(self.ui.sounds.select)
end
function Medals:turn(by,touch)
  if self.page+by<0 or self.page+by>=self.pages then return end
  self.ui:effect(self.ui.sounds.select)
  self.scroll={by=by,at=0,from=self.page}
  self.page=self.page+by
  if not touch then self.cursor=self.cursor-5*by
  elseif self.cursor~=back then self.cursor=0 end
end

function Medals:tick()
  local s=self.scroll
  if s then
    s.at=s.at+1
    if s.at>8 then self.scroll=nil end
  end
end
function Medals:key(key)
  if self.scroll then return end
  local at=self.cursor
  if key=="x" or key=="z" and at==back then self.left=true
  elseif at==back then if key=="up" then self:move(self.above) end
  elseif key=="up" then if at>=6 then self:move(at-6) end
  elseif key=="down" then
    if at>=24 then self.above=at;self:move(back) else self:move(at+6) end
  elseif key=="left" then if at%6==0 then self:turn(-1) else self:move(at-1) end
  elseif key=="right" then if at%6==5 then self:turn(1) else self:move(at+1) end end
end
function Medals:touch(x,y)
  if self.scroll then return end
  if Records.onReturn(x,y) then self:move(back,true);self.left=true
  elseif y>=68 and y<=99 and x<32 then self:turn(-1,true)
  elseif y>=68 and y<=99 and x>=224 then self:turn(1,true)
  elseif x>=32 and x<224 and y>=28 and y<148 then self:move(floor((y-28)/24)*6+floor((x-32)/32),true) end
end

-- They look like the first ones in the Pokédex.
local function first(p,name,species) return ((p[name] or {})[tostring(species)] or {})[1] end

function Medals:bottom()
  local ui,p=self.ui,self.ui.player
  local s,page,shift=self.scroll,self.page,0
  if s then
    -- The old page moves out for four frames, then the new one moves in.
    page=s.at<4 and s.from or self.page
    shift=(s.at<4 and -s.at or 8-s.at)*64*s.by
  end
  g.draw(Records.image(ui,44,46,42),0,0)
  g.draw(Records.image(ui,44,47,42),shift%512,0);g.draw(Records.image(ui,44,47,42),shift%512-256,0)
  local art,arrow=Records.cursor(ui),ui:sprites(Records.path,24,25,26,27)
  for i=0,size-1 do
    local species=self.species[page*size+i+1]
    if species then ui:icon({species=species,form=first(p,"seenForms",species)},32+32*(i%6)+shift,16+24*floor(i/6)) end
  end
  -- The mark of a medalist lies over the icons.
  local mark=ui.shared.medalist
  if not mark then
    mark=require("src.core.game4.UiArt").tiles(ui.cart,Records.path,48,42,2,2)
    ui.shared.medalist=mark
  end
  for i=0,size-1 do
    local species=self.species[page*size+i+1]
    if species and Save.medals(p,species)==31 then g.draw(mark,(i%6*4+6)*8+shift,(floor(i/6)*3+4)*8) end
  end
  if self.page>0 then arrow:draw(0,ui.tick,16,84) end
  if self.page<self.pages-1 then arrow:draw(1,ui.tick,240,84) end
  Records.write(ui,127,nil,0,0,1)
  Records.write(ui,128,{("%3d"):format(Records.medalists(p))},0,20,1)
  ui:message(314,129,{tostring(self.page+1),tostring(self.pages)},120,0,40)
  Records.back(ui)
  if Records.goals(p) then
    local trust=Records.trust(ui.cart,p)
    Records.write(ui,113+trust,nil,0,22,1)
    for i=0,9 do art:draw(i<trust and 1 or 0,ui.tick,8+16*i,152) end
  end
  if self.cursor==back then art:draw(self.touched and 13 or 12,ui.tick,224,176)
  elseif not s then
    art:draw(self.touched and 15 or 14,ui.tick,48+32*(self.cursor%6),36+24*floor(self.cursor/6))
  end
end

function Medals:top()
  local ui,species=self.ui,self:chosen()
  g.draw(Records.image(ui,45,49,43),0,0)
  -- The ribbon of a medalist hides the feet.
  if species then
    local p=ui.player
    local look=Forms.look(species,first(p,"seenForms",species),p.spinda)
    g.draw(Portrait.get(ui.cart,look,false,1,first(p,"seenGenders",species)==1),8,72)
    ui:write(ui:text(314,124,{ui:text(237,species)}),56,8)
  end
  local medals=species and Save.medals(ui.player,species) or 0
  if medals==31 then
    g.draw(Records.image(ui,45,50,43),0,0)
    -- Its window has colours of its own.
    local colors=ui:palette(Records.path,43)
    g.setColor(colors[16+3]);g.rectangle("fill",16,144,64,32);g.setColor(1,1,1)
    local y=144
    for line in ui:text(314,126):gmatch("[^\n]+") do
      ui:write(line,48,y,{align="center",colors=colors,bank=1})
      y=y+16
    end
  end
  local art=ui:sprites(Records.path,4,5,6,7)
  for i=0,4 do
    local at=names[i+1]
    ui:write(ui:text(314,4,{ui:text(313,15+i)}),at[1]*8,at[2]*8)
    if floor(medals/2^i)%2==1 then art:draw(i,ui.tick,places[i+1][1],places[i+1][2],{palette=i}) end
  end
end

return Medals
