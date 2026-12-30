-- The pages of one Pokémon, behind DETAILS: four tabs along the bottom.
local Sound = require("src.core.game4.field.Sound")
local Pages = {}

-- The last tab only leads back to the list.
local Leave={setup=function() end,page={}}
function Leave.page.lower(self,kit)
  kit:back(2)
  local lit=self.lit and self.lit[1]=="leave"
  love.graphics.draw(kit:layer(102,101,2,{key=lit and "lit",at=lit and function(col,row,entry)
    if col>=6 and col<26 and row>=9 and row<13 then return entry%4096+11*4096 end
  end}))
  kit:print(self:message(174),140,80,2,1,15,12,"center",4)
end
function Leave.page.upper(self,kit)
  kit:back(18)
  love.graphics.draw(kit:layer(104,103,18))
  kit:print(self:message(173),16,0,18,2,2,1,nil,4)
end
function Leave.input(self,key,x,y)
  if key=="left" then return 3 elseif key=="right" then return 1 end
  if key=="z" then return "back" end
  if x and self.hit({{72,103,48,207}},x,y) then
    self:effect(Sound.cancel)
    self:light("leave",6,20)
    return "gone"
  elseif x then self:missed() end
end

local function tabs(self,kit)
  local bar=self.bars.tabs
  if not bar or bar.row>=24 then return end
  local lit=self.lit and self.lit[1]=="tabs" and self.lit
  local caught=self.data:caught(self.species)
  love.graphics.draw(kit:layer(4,11,2,{key=(lit and lit[2] or "").."/"..tostring(caught),at=function(col,_,entry)
    if lit and col>=lit[2] and col<lit[2]+lit[3] then return entry%4096+6*4096 end
    if not caught and col>=8 and col<16 then return entry%4096+11*4096 end
  end}),0,bar.row*8)
  if bar.row==20 and not self.cursorOff then kit:sprite("main",3,32*(2*self.tab-1),176,{pal=4,tick=self.tick}) end
end

local screens={require("src.core.game4.dex.Area"),require("src.core.game4.dex.Size"),
  require("src.core.game4.dex.Forms"),Leave}
for _,screen in ipairs(screens) do screen.page.buttons=tabs end
local boxes={{168,183,7,57},{168,183,71,121},{168,183,135,185},{168,183,199,249}}

-- back continues the list the entry was opened from.
function Pages.enter(self,species,back)
  self.species,self.tab,self.cursorOff=species,1,true
  self:bar("tabs",20,24)
  local screen=screens[1]
  while true do
    screen.setup(self)
    self:page(screen.page)
    -- On one screen the picture comes first.
    if not self:dual() then self.view=1 end
    self:fade(0,4)
    self:settle("tabs")
    self.cursorOff=nil
    local to,touched
    while not to do
      local key,x,y=self:poll()
      local box=x and self.hit(boxes,x,y)
      if box==4 or key=="x" then to="back"
      elseif not box then to,touched=screen.input(self,key,x,y)
      elseif box~=2 or self.data:caught(species) then to,touched=box,true end
      if to==self.tab and to~=2 then
        self:effect(touched and self.open or self.move)
        self:light("tabs",8*to-8,8)
        to=nil
      end
    end
    if to=="back" then
      self:effect(Sound.cancel)
      self.tab=4
      self:light("tabs",24,8)
    elseif to~="gone" then
      self:effect(touched and self.open or self.move)
      self.tab=to
      self:light("tabs",8*to-8,8)
    end
    if to=="back" or to=="gone" then break end
    self:fade(16,4)
    screen=screens[to]
  end
  self.cursorOff=true
  self:bar("tabs",24)
  self:fade(16)
  self:settle("tabs")
  self.species=nil
  return back(self)
end

return Pages
