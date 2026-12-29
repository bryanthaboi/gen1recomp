-- Word entry, overlay 110. Art is archive a/0/4/3; labels are banks 145, 146.
local Phrases=require("src.core.game5.script.Phrases")
local Scenes=require("src.core.game5.Scenes")
local Words={}
Words.__index=Words
local floor=math.floor
local FADE=16/60

-- Overlay 110 +0xa324, +0xa202 and the rectangles near +0xa3a0.
local labels={0,1,2,3,11,5,12,6,7,8,10,9}
local letters="ABCDEFGHIJKLMNOPQRSTUVWXYZ!"
local confirm={x=184,y=144,w=72,h=24,act="confirm"}
local quit={x=184,y=168,w=72,h=24,act="quit"}
local rows,columns=7,2

function Words.new(g,mode,start)
  local self=setmetatable({g=g,mode=mode,at=g.time,groups={},letters={}},Words)
  if mode=="sentence" then self.kind,self.id=start.kind,start.id end
  self.fixed,self.kinds=start.fixed,start.kinds or 7
  self[1],self[2]=start[1],start[2]
  self:edit()
  return self
end

function Words:count()
  return self.mode=="sentence" and Phrases.slots(self.g.text,self.kind,self.id) or self.mode
end

function Words:complete()
  for i=1,self:count() do if self[i]==Phrases.blank then return false end end
  return true
end

-- Lay the sentence out line by line, keeping a box for each open word.
function Words:layout()
  local g=self.g
  local parts,slots={},{}
  if self.mode~="sentence" then
    for i=1,self.mode do
      slots[i]={x=self.mode==1 and 80 or i==1 and 24 or 136,y=16,w=self.mode==1 and 96 or 96,h=16}
    end
  else
    local y=11
    for line in (Phrases.sentence(g.text,self.kind,self.id).."\n"):gmatch("(.-)\n") do
      local x=12
      local function plain(s)
        if s~="" then parts[#parts+1]={x=x,y=y,s=s} x=x+g.font:width(s) end
      end
      local at=1
      for from,slot,to in line:gmatch("(){011c:(%d)}()") do
        plain(line:sub(at,from-1))
        local i=tonumber(slot)+1
        local w=self[i]==Phrases.blank and 96 or math.max(96,g.font:width(Phrases.word(g.text,self[i]))+4)
        slots[i]={x=x,y=y,w=w,h=16}
        x,at=x+w,to
      end
      plain(line:sub(at))
      y=y+16
    end
  end
  return parts,slots
end

function Words:targets()
  local out={}
  if self.stage=="edit" then
    if self.mode=="sentence" and not self.fixed then out[1]={x=0,y=168,w=168,h=24,act="sentence"} end
    local _,slots=self:layout()
    for i,slot in ipairs(slots) do out[#out+1]={x=slot.x,y=slot.y,w=slot.w,h=16,act="slot",slot=i} end
    out[#out+1],out[#out+2]=confirm,quit
  elseif self.stage=="group" then
    for i=0,Phrases.groups-1 do out[i+1]={x=6+i%3*80,y=70+floor(i/3)*24,w=76,h=20,act="group",index=i} end
    out[#out+1]={x=0,y=168,w=96,h=24,act="letters"}
    out[#out+1]=quit
  elseif self.stage=="letter" then
    for i=0,Phrases.letters-1 do
      local column=i<26 and i%10 or 9
      out[i+1]={x=8+column*24+(column>=5 and 8 or 0),y=64+floor(i/10)*24,w=16,h=16,act="letter",index=i}
    end
    out[#out+1]={x=0,y=168,w=96,h=24,act="groups"}
    out[#out+1]={x=100,y=168,w=72,h=24,act="search"}
    out[#out+1]=quit
  else
    for row=0,rows-1 do
      for column=0,columns-1 do
        local index=(self.top+row)*columns+column+1
        if self.list[index] then
          out[#out+1]={x=16+column*112,y=12+row*24,w=100,h=24,act="word",index=index}
        end
      end
    end
  end
  return out
end

function Words:focus(match)
  local targets=self:targets()
  self.cursor=1
  for i,t in ipairs(targets) do if match(t) then self.cursor=i break end end
end

function Words:edit(slot)
  self.stage,self.prefix="edit",""
  self:focus(function(t) return t.act=="slot" and t.slot==(slot or 1) end)
end

function Words:open(stage,list)
  self.stage,self.list,self.top=stage,list,0
  if stage~="list" then self.from=stage end
  self.cursor=1
end

local function sound(self,id) if self.g.audio then self.g.audio:effect(id) end end

function Words:cycle(step)
  self.id=self.id+step
  if self.id<0 then
    self.kind=(self.kind-1)%self.kinds
    self.id=Phrases.sentences(self.g.text,self.kind)-1
  elseif self.id>=Phrases.sentences(self.g.text,self.kind) then
    self.kind,self.id=(self.kind+1)%self.kinds,0
  end
  for i=self:count()+1,2 do self[i]=Phrases.blank end
end

function Words:matches()
  local first=letters:find(self.prefix:sub(1,1),1,true)
  local out={}
  for _,id in ipairs(Phrases.letter(self.g,first-1)) do
    if #self.prefix==1 or Phrases.word(self.g.text,id):upper():sub(1,#self.prefix)==self.prefix then
      out[#out+1]=id
    end
  end
  return out
end

function Words:group(index)
  self.groups[index]=self.groups[index] or Phrases.group(self.g,index)
  return self.groups[index]
end

function Words:search()
  local found=self.prefix~="" and self:matches() or {}
  if #found==0 then return sound(self,1367) end
  sound(self,1357)
  self:open("list",found)
end

function Words:activate(t)
  local act=t.act
  if act=="slot" then
    self.slot=t.slot
    sound(self,1357)
    self:open("group")
  elseif act=="sentence" then sound(self,1352) self:cycle(1)
  elseif act=="confirm" then
    if not self:complete() then return sound(self,1367) end
    sound(self,1357)
    return true,self
  elseif act=="quit" then return self:back()
  elseif act=="letters" or act=="groups" then
    sound(self,1357)
    self:open(act=="letters" and "letter" or "group")
    self.prefix=""
  elseif act=="letter" then
    local before=self.prefix
    self.prefix=before..letters:sub(t.index+1,t.index+1)
    if #self:matches()==0 then self.prefix=before return sound(self,1367) end
    sound(self,1357)
  elseif act=="search" then self:search()
  elseif act=="group" then
    if #self:group(t.index)==0 then return sound(self,1367) end
    sound(self,1357)
    self:open("list",self:group(t.index))
  elseif act=="word" then
    sound(self,1357)
    self[self.slot]=self.list[t.index]
    local nextSlot
    for i=1,self:count() do if self[i]==Phrases.blank then nextSlot=i break end end
    self:edit(nextSlot)
    if not nextSlot then self:focus(function(x) return x.act=="confirm" end) end
  end
end

function Words:back()
  sound(self,1361)
  if self.stage=="edit" then return true end
  if self.stage=="list" then
    self:open(self.from)
  elseif self.stage=="letter" and self.prefix~="" then self.prefix=self.prefix:sub(1,-2)
  else self:edit(self.slot) end
end

local ways={up={0,-1},down={0,1},left={-1,0},right={1,0}}
function Words:move(key)
  local targets=self:targets()
  local here=targets[self.cursor]
  local way=ways[key]
  if self.stage=="edit" and here.act=="sentence" and way[1]~=0 then
    self:cycle(way[1])
    return sound(self,1352)
  end
  if self.stage=="list" then
    local index=here.index+way[1]+way[2]*columns
    if way[1]~=0 and floor((index-1)/columns)~=floor((here.index-1)/columns) or index<1 then return end
    if index>#self.list then
      if floor((here.index-1)/columns)==floor((#self.list-1)/columns) then return end
      index=#self.list
    end
    local row=floor((index-1)/columns)
    self.top=math.max(row-rows+1,math.min(self.top,row))
    self:focus(function(t) return t.index==index end)
    return sound(self,1352)
  end
  local best,score
  for i,t in ipairs(targets) do
    local dx,dy=t.x+t.w/2-here.x-here.w/2,t.y+t.h/2-here.y-here.h/2
    local ahead=dx*way[1]+dy*way[2]
    local aside=math.abs(dx*way[2])+math.abs(dy*way[1])
    if i~=self.cursor and ahead>4 and (way[1]==0 or aside<12) then
      local n=ahead+(way[1]==0 and dy~=0 and math.abs(dy)*4+aside or aside*4)
      if not score or n<score then best,score=i,n end
    end
  end
  if best then self.cursor=best sound(self,1352) end
end

function Words:page(step)
  local last=math.max(0,math.ceil(#self.list/columns)-rows)
  local index=self:targets()[self.cursor].index-self.top*columns
  self.top=math.max(0,math.min(last,self.top+step*rows))
  self.cursor=math.min(index,#self:targets())
  sound(self,1352)
end

function Words:ready() return not self.close and self.g.time-self.at>=FADE end

function Words:press(key)
  if not self:ready() then return end
  if ways[key] then return self:move(key)
  elseif key=="a" then return self:activate(self:targets()[self.cursor])
  elseif key=="b" then return self:back()
  elseif key=="start" then
    if self.stage=="letter" then return self:search()
    elseif self.stage=="edit" then self:focus(function(t) return t.act=="confirm" end) end
  elseif self.stage=="list" and (key=="x" or key=="y") then self:page(key=="x" and -1 or 1)
  elseif key=="select" and (self.stage=="group" or self.stage=="letter") then
    self:activate({act=self.stage=="group" and "letters" or "groups"})
  end
end

function Words:tap(x,y)
  if not self:ready() then return end
  if self.stage=="list" then
    if y>=180 then return self:back() end
    if x>=232 then return self:page(y<96 and -1 or 1) end
  end
  for i,t in ipairs(self:targets()) do
    if x>=t.x and x<t.x+t.w and y>=t.y and y<t.y+t.h then
      self.cursor=i
      return self:activate(t)
    end
  end
end

function Words.run(g,mode,start)
  g.mode,g.words="words",Words.new(g,mode,start)
  local result=coroutine.yield()
  g.words.close=g.time
  Scenes.timed(g,"words",FADE)
  g.words=nil
  return result
end

local function art(self)
  if self.art then return self.art end
  local Art=require("src.core.game4.UiArt")
  local cart,path=self.g.cart,Phrases.art
  local function screen(tiles,map,pal,opts) return Art.screen(cart,path,tiles,map,pal,opts) end
  self.art={
    back=screen(16,28,3,{opaque=true}), box=screen(14,25,3), group=screen(15,27,3), letter=screen(15,26,3),
    list=screen(17,29,3,{opaque=true}), top=screen(18,30,4,{opaque=true}), prompt=screen(18,24,4),
  }
  local image=self.art.letter
  self.art.keys=love.graphics.newQuad(0,0,256,136,image:getDimensions())
  self.art.edge=love.graphics.newQuad(0,176,256,16,image:getDimensions())
  for name,cell in pairs({word=1,button=3,key=4,row=5}) do
    self.art["cursor"..name]=Art.cell(cart,path,19,36,cell,7,nil,2)
  end
  return self.art
end

local white={color={1,1,1},shadow=false}
local middle={color={1,1,1},shadow=false,align="center"}
local help={edit=22,group=27,letter=25,list=24}

function Words:prompt(y)
  local lg=love.graphics
  local a=art(self)
  lg.draw(a.prompt,0,y)
  self.g.font:draw(self.g.text:get(146,self.stage=="edit" and (self.mode~="sentence" or self.fixed) and 23
    or self.stage=="list" and self.from=="letter" and 26 or help[self.stage]),24,y+42)
end

-- The names of the word groups, dark while a sentence is edited.
function Words:names()
  local g,lg=self.g,love.graphics
  local r=lg.getColor()
  lg.draw(self.art.group)
  local style={color={r,r,r},shadow=false,align="center"}
  for i=0,Phrases.groups-1 do
    g.font:draw(g.text:get(145,#self:group(i)==0 and 13 or labels[i+1]),44+i%3*80,72+floor(i/3)*24,style)
  end
end

function Words:draw(index)
  local g,lg,a=self.g,love.graphics,art(self)
  local function label(id) return g.text:get(146,id) end
  lg.setColor(1,1,1,1)
  if index==1 then
    lg.draw(a.top)
    self:prompt(0)
  else
    lg.draw(a.back)
    local targets=self:targets()
    local t=targets[self.cursor]
    local function mode(id) g.font:draw(label(id):match("^(.-):"),8,172,white) end
    if self.stage=="list" then
      lg.draw(a.list)
      for _,t in ipairs(targets) do
        g.font:draw(Phrases.word(g.text,self.list[t.index]),t.x+10,t.y+4)
      end
      local last=math.max(1,math.ceil(#self.list/columns)-rows)
      lg.setColor(0.2,0.85,0.85,1)
      lg.rectangle("fill",240,8+floor(self.top/last*131),8,12)
      lg.setColor(1,1,1,1)
    else
      lg.draw(a.box)
      local parts,slots=self:layout()
      for _,part in ipairs(parts) do g.font:draw(part.s,part.x,part.y) end
      for i,slot in ipairs(slots) do
        lg.setColor(23/31,23/31,23/31)
        lg.rectangle("fill",slot.x,slot.y,slot.w,16)
        lg.setColor(1,1,1,1)
        if self[i]~=Phrases.blank then g.font:draw(Phrases.word(g.text,self[i]),slot.x+2,slot.y) end
      end
      if self.stage=="edit" then
        if self.mode=="sentence" and not self.fixed then g.font:draw("<   "..label(16).."   >",84,172,middle) end
        if index then
          lg.setColor(0.45,0.45,0.45)
          self:names()
          lg.setColor(1,1,1)
        else self:prompt(40) end
        g.options.buttons:draw(label(14),confirm.x,confirm.y,72,targets[self.cursor].act=="confirm")
      elseif self.stage=="group" then
        self:names()
        mode(25)
      else
        lg.draw(a.letter,a.keys,0,0)
        lg.draw(a.letter,a.edge,0,136)
        g.font:draw(self.prefix,128,22,{align="center"})
        for i=0,Phrases.letters-1 do
          g.font:draw(letters:sub(i+1,i+1),targets[i+1].x+8,targets[i+1].y,middle)
        end
        mode(27)
        g.font:draw(label(18),136,172,middle)
      end
      g.options.buttons:draw(label(15),quit.x,quit.y,72,t.act=="quit",true)
    end
    local cursor=(t.act=="slot" or t.act=="sentence" or t.act=="letters" or t.act=="groups")
      and a.cursorword or t.act=="letter" and a.cursorkey or a.cursorbutton
    lg.setColor(1,1,1,1)
    if t.act=="word" then a.cursorrow(t.x+46,t.y+12)
    elseif t.act~="confirm" and t.act~="quit" then cursor(floor(t.x+t.w/2),floor(t.y+t.h/2)) end
  end
  local t=(self.close and FADE-(g.time-self.close) or g.time-self.at)*60
  lg.setColor(0,0,0,1-math.max(0,math.min(16,floor(t)))/16)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(1,1,1,1)
end

return Words
