-- The cover of the Pokédex, the list behind it and the list of what a search
-- found. The cover slides off to the left over the list.
local Entry = require("src.core.game4.dex.Entry")
local Data = require("src.core.game4.dex.Data")
local Language = require("src.core.game4.dex.Language")
local Sound = require("src.core.game4.field.Sound")
local List = {}
local floor = math.floor

-- PokedexApp_RunSearch without any wishes, and the cursor on the last Pokémon
-- looked at, or else the first.
function List.fill(self)
  local found=self.data:search(self.national,Data.criteria())
  self.found,self.results=found,nil
  self.entries=self.data:entries(self.national,found)
  self.total,self.owned=#found,self.data:count(found)
  local at=found[1]
  for _,id in ipairs(found) do if id==self.resume.species then at=id end end
  local position=at and self.data:number(self.national,at)-1 or 0
  self.cursor,self.first=position%15,floor(position/15)
end

function List.species(self) return self.entries[self.first*15+self.cursor+1] end

function List.remember(self)
  self.resume.species=List.species(self) or self.resume.species
  self.resume.national=self.national
end

-- The bar's length goes by how many are listed, its place by the page.
local limits={15,45,90,135,180,225,270,315,360,405,450,495}
local function bar(self)
  local kind=1
  while kind<12 and self.entries.last>limits[kind] do kind=kind+1 end
  local length=0x76-8*kind
  return 10+kind,length,21+floor(length/2),131-floor(length/2)
end
local function barY(self,page)
  local _,_,low,high=bar(self)
  if page==self.entries.pages then return high end
  return low+floor(floor((high-low)*256/self.entries.pages)*page/256)
end

-- Holding the bar moves it freely and turns the pages under it.
local function drag(self,y)
  local _,_,low,high=bar(self)
  y=math.max(low,math.min(high,y))
  self.barY=y
  if self.entries.pages==0 then return end
  local page=math.min(self.entries.pages,floor((y-low)*256/floor((high-low)*256/self.entries.pages)))
  if page==self.first then return end
  self.first=page
  self:effect(self.move)
end

local function scrollbar(self,x,y)
  local _,length=bar(self)
  local at=barY(self,self.first)
  if math.abs(x-242)<=11 and math.abs(y-at)<=floor(length/2) then
    while self.stylus and self.stylus:held() do
      local _,to=self.stylus:held()
      if to then drag(self,to) end
      self:wait()
    end
  else drag(self,y) end
  self.barY=nil
end

-- Fifteen steps of a row of tiles.
local function turn(self,by,wrap)
  if self.first+by<0 or self.first+by>self.entries.pages then return end
  self:effect(self.open)
  self.hideCursor=true
  local from=barY(self,self.first)
  local step=floor(math.abs(barY(self,self.first+by)-from)/15)*by
  self:wait(15,function(i)
    self.roll=8*i*by
    self.barY=from+step*i
  end)
  if wrap then self.cursor=self.cursor-10*by end
  self.first,self.roll,self.barY,self.hideCursor=self.first+by,nil,nil,nil
end

-- Numbers of a page, in tiles: a ball for the caught, and three digits.
local function numbers(self,kit,page)
  local list,results,pages=self.entries,self.results,self.entries.pages
  local key=("list%s/%s/%d/%d"):format(tostring(self.national),tostring(results),page,#self.found)
  return kit:layer(3,10,2,{w=32,h=15,key=results and self.searched..key or key,at=function(col,row,_,source)
    local entry=source[row%5*32+col]
    local j=floor((col-4)/5)
    if row%5~=1 or col<4 or col>28 or (col-4)%5>3 or page>pages then return entry end
    local index=page*15+floor(row/5)*5+j+1
    local id=list[index]
    if results and not id or not results and index>list.last then return entry end
    local caught=id and self.data:caught(id)
    local part=(col-4)%5
    if part==0 then return caught and 0x1002 or entry end
    local n=results and self.data:number(self.national,id) or index
    return 0x1000+(caught and 3 or 14)+floor(n/10^(3-part))%10
  end})
end

local function pageOf(self,kit,page,y,summary)
  local g=love.graphics
  g.draw(numbers(self,kit,page),0,y)
  for i=0,14 do
    local id=self.entries[page*15+i+1]
    if id then
      g.setColor(1,1,1,self.data:caught(id) and 1 or 6/16)
      local form=self.data:first(id)
      kit:icon(id,form,32+i%5*40,8+floor(i/5)*40+y)
    end
  end
  g.setColor(1,1,1)
  if summary and page==0 then kit:sprite("main",28,48,24+y,{pal=1}) end
end

-- The grid with everything on it, for the list and for results.
function List.grid(self,kit)
  local g=love.graphics
  kit:back(2)
  for y=0,4 do g.draw(kit:layer(3,10,2,{w=32,h=5}),0,y*40) end
  kit:clip(0,0,256,120,function()
    local roll=self.roll or 0
    pageOf(self,kit,self.first,-roll,self.results)
    if roll~=0 then pageOf(self,kit,self.first+(roll>0 and 1 or -1),(roll>0 and 120 or -120)-roll,self.results) end
  end)
  local kind=bar(self)
  kit:sprite("main",4,242,76,{pal=1})
  kit:sprite("main",kind,242,self.barY or barY(self,self.first),{pal=1})
  local rolling=self.roll or 0
  kit:sprite("main",rolling<0 and 6 or self.first==0 and 7 or 5,242,12,{pal=1})
  kit:sprite("main",rolling>0 and 9 or self.first==self.entries.pages and 10 or 8,242,140,{pal=1})
  if not self.hideCursor then
    kit:sprite("main",1,48+self.cursor%5*40,24+floor(self.cursor/5)*40,{tick=self.tick})
  end
end

function List.nameBar(self,kit)
  love.graphics.draw(kit:layer(4,9,2),0,120)
  local species=not self.hideCursor and List.species(self)
  if not species then return end
  local worldwide=Language.any(self.player)
  kit:print(self:name(species,self.language),80+(worldwide and 56 or 44),128,2,0,2,1,"center")
  if not worldwide then return end
  if (self.player.dexLanguages or {})[tostring(species)] then
    kit:sprite("main",24,64,136,{pal=1})
    kit:sprite("main",25,184,136,{pal=1})
  end
  kit:sprite("language",self.language,92,136)
end

-- Buttons that can't be used are grey.
function List.strip(self,kit,name,map,off)
  local at=self.bars[name]
  if not at or at.row>=24 then return end
  local lit=self.lit and self.lit[1]==name and self.lit
  love.graphics.draw(kit:layer(4,map,2,{key=(lit and lit[2] or "").."/"..tostring(off),at=function(col,_,entry)
    if lit and col>=lit[2] and col<lit[2]+lit[3] then return entry%4096+6*4096 end
    if off~=nil and col>=8 and col<24 then return entry%4096+(off and 11*4096 or 0) end
  end}),0,at.row*8)
end

-- The cover on both screens, wherever it has slid to.
function List.cloak(self,kit)
  local g=love.graphics
  local x=-self.scroll
  if self.scroll<256 then
    local plain=not self.player.nationalDex
    g.draw(kit:layer(1,0,2,{key=plain and "johto",at=plain and function(col,row,entry)
      if row>=15 and row<=16 and col>=3 and col<=28 then return floor(entry/4096)*4096+0x16 end
    end}),x,0)
    g.draw(kit:layer(1,self.national and 8 or 7,2),40+x,24)
    for i=0,1 do
      local left=(i==0 and 16 or 144)+x
      kit:print(self:message(i),left+96,72,2,9,15,8,"right")
      kit:digits(i==0 and self.total or self.owned,(i==0 and 88 or 216)+x,92)
    end
    if not plain then kit:sprite("main",23,(self.national and 112 or 144)+x,128,{pal=1}) end
  end
  if self.scroll>0 then g.draw(kit:layer(1,0,2,{x=32}),256+x,0) end
end
function List.lid(self,kit)
  if self.scroll<256 then love.graphics.draw(kit:layer(17,16,18),-self.scroll,0) end
end

local page={}
function page.lower(self,kit)
  if self.scroll>0 then List.grid(self,kit) end
  if self.named then List.nameBar(self,kit) end
  List.cloak(self,kit)
end
function page.upper(self,kit)
  if self.scroll>0 then
    kit:back(18)
    Entry.draw(self,kit,List.species(self),self.first*15+self.cursor>=self.entries.last)
  end
  List.lid(self,kit)
end
function page.buttons(self,kit)
  List.strip(self,kit,"cover",5)
  List.strip(self,kit,"list",6,not List.species(self))
end
List.page=page

local function national(self,on)
  if not self.player.nationalDex or self.national==on then return end
  self:effect(self.switch)
  List.remember(self)
  self.national,self.resume.national=on,on
  List.fill(self)
end

local coverBoxes={{112,143,96,160},{0,151,0,255},{152,187,0,63},{152,187,64,191},{152,187,192,255}}

function List.cover(self)
  self:page(page)
  self.scroll,self.dark,self.named=0,0,nil
  self:bar("cover",19,19)
  while true do
    local key,x,y=self:poll()
    local box=x and self.hit(coverBoxes,x,y)
    if box==1 and not self.player.nationalDex then box=2 end
    if key=="z" or key=="escape" or box==4 then
      self:effect(self.start)
      self:light("cover",8,16)
      return List.open(self)
    elseif key=="y" or box==3 then
      self:effect(self.open)
      self:light("cover",0,8)
      return List.search(self,"cover")
    elseif key=="x" or box==5 then
      self:effect(Sound.cancel)
      self:light("cover",24,8)
      self:fade(16,3)
      return self:close()
    elseif key=="left" then national(self,true)
    elseif key=="right" then national(self,false)
    elseif box==1 then
      -- The switch follows the finger across.
      if x>=(self.national and 96 or 128) and x<(self.national and 128 or 160) then
        while true do
          local at,down=nil,nil
          if self.stylus then at,down=self.stylus:held() end
          if not at or at<92 or at>=164 or down<112 or down>=144 then break end
          national(self,at<128)
          self:wait()
        end
      else national(self,x<128) end
    elseif box==2 then
      -- The cover can be pulled aside.
      self:effect(self.start)
      while true do
        local at=self.stylus and self.stylus:held()
        if not at then break end
        self.scroll=math.max(0,math.min(255,x-at))
        self:wait()
      end
      if self.scroll>=64 then return List.open(self) end
      while self.scroll>0 do self.scroll=math.max(0,self.scroll-16);self:wait() end
    end
  end
end

function List.open(self)
  self:bar("cover",24)
  local shown
  while true do
    self.scroll=math.min(256,self.scroll+16)
    if not shown and self.scroll>=192 and self.bars.cover.row==24 then
      shown=true
      self:bar("list",19,24)
    end
    self:wait()
    if shown and self.scroll==256 then break end
  end
  self:settle("list")
  return List.browse(self)
end

function List.shut(self)
  self.named=nil
  self:bar("list",24)
  local shown
  while true do
    self.scroll=math.max(0,self.scroll-16)
    if not shown and self.scroll<64 and self.bars.list.row==24 then
      shown=true
      self:bar("cover",19,24)
    end
    self:wait()
    if shown and self.scroll==0 then break end
  end
  self:settle("cover")
  return List.cover(self)
end

local listBoxes={{4,123,27,226},{0,124,0,23},{5,20,231,252},{131,146,231,252},{21,130,231,252},
  {152,187,0,63},{152,187,64,127},{152,187,128,191},{152,187,192,255},{128,143,48,79},{128,143,168,199}}

-- Moves the cursor, by keys and by touch. Gives what was chosen: "open",
-- "back" and the like.
function List.choose(self,boxes)
  while true do
    local key,x,y=self:poll()
    local box=x and self.hit(boxes,x,y)
    if box==1 then
      local at=floor((x-27)/40)+5*floor((y-4)/40)
      if at==self.cursor then return "open",true end
      self.cursor=at
      self:effect(self.open)
    elseif box==2 then return "pull",x
    elseif box==3 then turn(self,-1) elseif box==4 then turn(self,1)
    elseif box==5 then scrollbar(self,x,y)
    elseif box==6 or key=="y" then self:effect(self.open);return "search"
    elseif box==7 or key=="c" then return "cry"
    elseif box==8 or key=="z" then return "open"
    elseif key=="select" then self:speak(List.species(self),1)
    elseif (box==10 or box==11) and (self.player.dexLanguages or {})[tostring(List.species(self))] then
      self:speak(List.species(self),box==10 and -1 or 1)
    elseif box==9 or key=="x" then self:effect(Sound.cancel);return "back"
    elseif key=="escape" then return "start"
    elseif key=="l" then turn(self,-1) elseif key=="r" then turn(self,1)
    elseif key=="up" or key=="down" then
      local by=key=="up" and -5 or 5
      if self.cursor+by<0 then turn(self,-1,true) elseif self.cursor+by>14 then turn(self,1,true)
      else
        self.cursor=self.cursor+by
        self:effect(self.move)
      end
    elseif key=="left" or key=="right" then
      local by=key=="left" and -1 or 1
      if self.cursor+by<0 then
        if self.first>0 then self.cursor=14;turn(self,-1) end
      elseif self.cursor+by>14 then
        if self.first<self.entries.pages then self.cursor=0;turn(self,1) end
      else
        self.cursor=self.cursor+by
        self:effect(self.move)
      end
    elseif x then self:missed() end
  end
end

function List.browse(self)
  self.named=true
  while true do
    local what,x=List.choose(self,listBoxes)
    local species=List.species(self)
    if what=="open" and species then
      self:effect(self.open)
      self:light("list",16,8)
      self.named=nil
      self:bar("list",24)
      self:fade(16)
      self:settle("list")
      List.remember(self)
      return require("src.core.game4.dex.Pages").enter(self,species,List.back)
    elseif what=="cry" and species then
      Entry.cry(self,species)
      self:light("list",8,8)
    elseif what=="search" then
      self:light("list",0,8)
      return List.search(self,"list")
    elseif what=="start" then
      self:effect(self.start)
      return List.shut(self)
    elseif what=="back" then
      List.remember(self)
      self:light("list",24,8)
      self.named=nil
      self:bar("list",24)
      for i=1,20 do
        self.scroll=math.max(0,self.scroll-16)
        if i>10 then self.dark=math.min(16,self.dark+3) end
        self:wait()
      end
      return self:close()
    elseif what=="pull" then
      self:effect(self.start)
      self.named=nil
      while true do
        local at=self.stylus and self.stylus:held()
        if not at then break end
        self.scroll=math.max(1,math.min(256,256+x-at))
        self:wait()
      end
      if self.scroll<192 then return List.shut(self) end
      while self.scroll<256 do self.scroll=math.min(256,self.scroll+16);self:wait() end
      self.named=true
    end
  end
end

-- Back from an entry or from the search.
function List.back(self)
  List.fill(self)
  self:page(page)
  self.view=2
  self.scroll,self.named=256,true
  self:bar("list",19,24)
  self:fade(0)
  self:settle("list")
  return List.browse(self)
end

function List.search(self,from)
  self:bar(from,24)
  self.named=nil
  List.remember(self)
  if from=="cover" then
    for _=1,16 do
      self.scroll,self.dark=self.scroll+16,math.min(16,self.dark+2)
      self:wait()
    end
  else self:fade(16) end
  self:settle(from)
  return require("src.core.game4.dex.Search").open(self)
end

return List
