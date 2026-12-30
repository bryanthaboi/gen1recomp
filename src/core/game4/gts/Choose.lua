-- src/gts/gts_selector.c
local Binary = require("src.import.gen5.Binary")
local Choose = {}
local floor = math.floor
local zukan = "a/0/7/4"

-- asm/gts_data.s:394
Choose.cells={{1,5},{5,5},{9,5},{13,5},{1,8},{5,8},{9,8},{13,8},{1,11}}
-- asm/gts_data.s:430
Choose.groups={{10,5,4,2},{10,6,1,3},{10,7,2,4},{10,8,3,1},{1,9,8,6},{2,10,5,7},{3,10,6,8},{4,10,7,5},{5,10,9,9},{9,1,10,10}}
-- asm/gts_data.s:361
local lists={{4,2},{4,5},{4,8},{4,11}}
-- asm/gts_data.s:322
local sexes={{4,3},{4,7},{4,11}}
Choose.chooser={15,0,3}
local BACK={"back",133,154,197,250}

function Choose:ofLetter(letter)
  self.letters=self.letters or {}
  if not self.letters[letter] then
    -- src/gts/gts_wanted.c:650
    local r=Binary.reader(self.cart:member(zukan,18+letter))
    local out={}
    for at=0,r.size-2,2 do
      local species=r.u16(at)
      if (self.player.seen or {})[tostring(species)] or (self.player.caught or {})[tostring(species)] then
        out[#out+1]=species
      end
    end
    self.letters[letter]=out
  end
  return self.letters[letter]
end

local function slide(self,out)
  local s=self.selector
  for i=1,4 do
    s.x=out and 128+32*i or 256-32*i
    self:wait(2)
  end
  s.ready=not out
end

local function boxes(rows)
  local out={}
  for i,row in ipairs(rows) do out[i]=row.box end
  return out
end

-- One page of buttons. rows have a text, the place of it, that of the cursor
-- and the box a touch has to hit; the last one is BACK.
local function page(self,map,rows,opts)
  local s=self.selector
  s.map,s.rows,s.at,s.page,s.pages=map,rows,opts.at or 1,opts.page,opts.pages
  if not s.ready then slide(self) end
  local back=#rows
  local last=s.at
  while true do
    local key,x,y=self:poll()
    local at,hit=s.at,nil
    if x then
      hit=self.hit(boxes(rows),x,y)
      if not hit and s.pages and y>=108 and y<=129 then
        if x>=143 and x<=160 then return "turn",-1 elseif x>=223 and x<=240 then return "turn",1 end
      end
    elseif key=="x" then
      self:effect("select")
      return "back"
    elseif key=="z" then hit=s.at
    elseif key and opts.moves then
      local way=({up=1,down=2,left=3,right=4})[key]
      local to=way and opts.moves[at][way]
      if to then s.at=at==back and way==1 and last<back and last or to end
    elseif key=="up" or key=="down" then s.at=(at-1+(key=="up" and -1 or 1))%back+1
    elseif s.pages and (key=="left" or key=="right") then return "turn",key=="left" and -1 or 1 end
    if s.at~=at then
      if at<back then last=at end
      self:effect("select")
    end
    if hit==back then
      self:effect("select")
      return "back"
    elseif hit and not rows[hit].off then
      self:effect("select")
      return hit
    end
  end
end

local function button(self) return {text=self:text(68),x=72,y=136,cursor={64,136},anim=48,box={BACK[2],BACK[3],BACK[4],BACK[5]}} end

local function cell(place,text,off,inset,anim)
  local x,y=place[1]*8,place[2]*8
  return {text=text,x=x+inset,y=y,cursor={x,y},anim=anim,off=off,box={y,y+20,x+128,x+143}}
end

local function letters(self,group,at)
  local rows={}
  local count=group==9 and 2 or 3
  for i=1,count do
    local letter=(group-1)*3+i-1
    rows[i]=cell(self.cells[i],self:text(188+letter),#self:ofLetter(letter)==0,5,47)
  end
  rows[#rows+1]=button(self)
  local moves={}
  for i=1,count do moves[i]={count+1,count+1,(i-2)%count+1,i%count+1} end
  moves[count+1]={count,1,count+1,count+1}
  self.selector.head={self:text(109+group),10,16}
  local got=page(self,32,rows,{moves=moves,at=at})
  self.selector.head=nil
  return got
end

-- src/gts/gts_selector.c:1372
local function list(self,entries,places,map,wide)
  local pages,turn=math.max(1,math.ceil(#entries/4)),0
  while true do
    local rows={}
    for i=1,4 do
      local entry,at=entries[turn*4+i],places[i]
      rows[i]={text=entry and entry.text or "",x=at[1]*8,y=at[2]*8,cursor={64,24*i},anim=wide,off=not entry,
        box={24*i-8,24*i+12,136,248}}
    end
    rows[5]=button(self)
    local got,by=page(self,map,rows,{at=self.selector.turned and self.selector.at or 1,page=turn+1,pages=pages})
    self.selector.turned=nil
    if got=="turn" then
      self.selector.turned=true
      if pages>1 then
        turn=(turn+by)%pages
        self:effect("page")
      end
    elseif got=="back" then return
    else return entries[turn*4+got] end
  end
end

local function open(self,run)
  self.selector={x=256}
  local value=run()
  self.selector.rows={}
  slide(self,true)
  self.selector=nil
  return value
end

function Choose:chooseSpecies()
  return open(self,function()
    local group,letter
    while true do
      local rows={}
      for i=1,9 do
        local any=false
        for at=(i-1)*3,math.min(25,i*3-1) do any=any or #self:ofLetter(at)>0 end
        rows[i]=cell(self.cells[i],self:text(109+i),not any,2,61)
      end
      rows[10]=button(self)
      group=page(self,34,rows,{moves=self.groups,at=group})
      if group=="back" then return end
      letter=nil
      repeat
        letter=letters(self,group,letter)
        if letter~="back" then
          local entries={}
          for i,species in ipairs(self:ofLetter((group-1)*3+letter-1)) do
            entries[i]={text=self:species(species),value=species}
          end
          local one=list(self,entries,lists,35,49)
          if one then return one.value end
        end
      until letter=="back"
    end
  end)
end

function Choose:chooseGender()
  return open(self,function()
    local rows={}
    for i,at in ipairs(sexes) do
      rows[i]={text=self:text(123+i),x=at[1]*8,y=at[2]*8,cursor={64,32*i},anim=49,box={32*i-8,32*i+12,136,248}}
    end
    rows[4]=button(self)
    local got=page(self,31,rows,{})
    return got~="back" and got-1 or nil
  end)
end

-- asm/gts_data.s:226
function Choose:chooseLevel(depositing)
  return open(self,function()
    local entries={{text=self:text(depositing and 128 or 159),min=1,max=100}}
    if depositing then
      entries[2]={text=self:text(129),min=1,max=9}
      for i=1,10 do entries[2+i]={text=self:text(129+i),min=10*i,max=100} end
    else
      for i=1,10 do entries[1+i]={text=self:text(159+i),min=10*i-9,max=10*i} end
    end
    return list(self,entries,{{3,2},{3,5},{3,8},{3,11}},35,49)
  end)
end

function Choose:ring(anim,x,y) self.kit:sprite("main",anim,x,y,{tick=self.tick/2}) end

function Choose:selection()
  local g,kit,s=love.graphics,self.kit,self.selector
  if not s.map then return end
  g.setColor(1,1,1)
  local tiles,first,pal=unpack(self.chooser)
  g.draw(kit:layer(tiles,first+s.map,pal,{w=16,h=20}),floor(s.x),0)
  local function print(text,x,y,dim,align) kit:print(text,s.x+x,y,3,1,dim and 8 or 15,dim and 9 or 14,align) end
  if s.head then print(s.head[1],s.head[2],s.head[3]) end
  for i,row in ipairs(s.rows) do
    if i==#s.rows then print(row.text,96,row.y,false,"center") else print(row.text,row.x,row.y,row.off) end
  end
  if s.pages then print(s.page.."/"..s.pages,68,110,false,"center") end
  if not s.ready then return end
  local row=s.rows[s.at]
  if row then self:ring(row.anim,s.x+row.cursor[1],row.cursor[2]) end
  if s.pages then
    kit:sprite("main",39,154,120)
    kit:sprite("main",38,228,120)
  end
end

return Choose
