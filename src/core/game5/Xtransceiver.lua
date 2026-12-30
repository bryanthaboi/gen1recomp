-- A call on the Xtransceiver, overlay 174. Archives a/1/3/1 and a/1/7/2.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local Clock=require("src.core.game5.Clock")
local Scenes=require("src.core.game5.Scenes")
local Call={}
local path,device,names="a/1/3/1","a/1/7/2",198
local floor=math.floor
local girl=5
-- 0x021b7484: the palette, picture and moving parts of each caller.
local people={[0]={20,28,51},{21,30,55},{22,32,59},{18,24,39},{23,34,43},{19,26,47}}
-- 0x021b7480: the palettes and pictures of the two views behind them.
local views={[0]={0,6},{3,12}}
local white={1,1,1}
local dark={0,0,0}

local function moving(path,cells,moves,tiles,palette,g)
  local bank=assert(Animation.nanr(Art.member(g.cart,path,moves)))
  local made={}
  return function(sequence,tick,x,y)
    local index=Animation.frame(bank,sequence,tick).index
    made[index]=made[index] or Art.cell(g.cart,path,tiles,cells,index,palette,nil,4)
    made[index](x,y)
  end,function(sequence) return bank.animations[sequence+1].duration end,
  function(sequence,tick) return Animation.frame(bank,sequence,tick).index==bank.animations[sequence+1].frames[1].index end
end

function Call.new(g,id)
  local data=g.cart:member(path,62+id)
  local period=Clock.period(g)
  local light=period<2 and 0 or period==2 and 1 or 2
  local self={g=g,screen=Call,panels={},lines={},ticks=0,started=g.time,
    wide=data:byte(3)==255 and data:byte(4)==255}
  local isGirl=g.player.gender=="girl"
  for i=0,3 do
    local who,view=data:byte(i+1),data:byte(i+5)
    if who~=255 then
      if who==0 and isGirl then who=girl end
      local person,behind=people[who],views[view]
      local panel={x=i%2*128,y=floor(i/2)*96,palette=person[1],picture=person[2],
        sky=behind[1]+light,scene=behind[2]+2*light,blink=0,after=0}
      panel.name=(who==0 or who==girl) and g.player.name or g.text:get(names,who)
      panel.part,panel.length,panel.first=moving(path,person[3]+2,person[3]+3,person[3]+1,person[3],g)
      self.panels[i]=panel
    end
  end
  for at=9,#data-3,4 do
    local kind,who,line=data:byte(at),data:byte(at+1),data:byte(at+2)+data:byte(at+3)*256
    if kind==0 then break end
    self.lines[#self.lines+1]={kind=kind,who=who,line=line}
  end
  return self
end

local function advance(self)
  local g=self.g
  local due=floor((g.time-self.started)*60+1e-6)
  while self.ticks<due do
    self.ticks=self.ticks+1
    for i,panel in pairs(self.panels) do
      -- 0x021b6eae
      panel.blink=panel.blink+love.math.random(1,2)
      if panel.blink>=150 then panel.blink,panel.eyes=0,0 end
      if panel.eyes then
        panel.eyes=panel.eyes+1
        if panel.eyes>=panel.length(0) then panel.eyes=nil end
      end
      -- The mouth goes on for 70 frames after the text.
      local talking=self.speaker==i and g.mode=="dialogue" and g:printing()
      if talking then panel.after=70 elseif self.speaker~=i then panel.after=0 end
      if panel.after>0 then panel.mouth=(panel.mouth or -1)+1
      elseif panel.mouth then
        panel.mouth=panel.mouth+1
        if panel.first(1,panel.mouth) then panel.mouth=nil end
      end
      if not talking and panel.after>0 then panel.after=panel.after-1 end
    end
  end
end

-- id is the call, 1 to 6. Runs between two black screens.
function Call.run(g,id)
  local self=Call.new(g,id)
  local speaker,talker,top,hold=g.speaker,g.talker,g.textTop,g.blackHold
  g.stage,g.speaker,g.talker,g.blackHold=self,"system",nil,nil
  Scenes.reveal(g,6)
  Scenes.timed(g,"stage",6/60)
  for _,entry in ipairs(self.lines) do
    if entry.kind==1 then
      self.speaker,self.spoke=entry.who,g.time
      -- 0x021b6af8: the words stay clear of the caller.
      g.textTop=entry.who>=2 or nil
      local text=g.text:get(191+id,entry.line):gsub("{0100:0}",function() return g.player.name end)
      g:say((text:gsub("{be01:0}\n?","\f"):gsub("{be00:0}","\n")))
      self.speaker=nil
    else
      Scenes.timed(g,"stage",entry.line/60)
    end
  end
  Scenes.cover(g,"stage",6)
  g.stage,g.speaker,g.talker,g.textTop,g.blackHold=nil,speaker,talker,top,hold
  for _,image in pairs(self.images or {}) do image:release() end
end

local function image(self,key,make)
  self.images=self.images or {}
  self.images[key]=self.images[key] or make()
  return self.images[key]
end

local function label(g,text,x,y)
  local font=g.font
  x=x+floor((96-font:width(text))/2)
  for _,at in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do font:draw(text,x+at[1],y+at[2],{color=dark,shadow=false}) end
  font:draw(text,x,y,{color=white,shadow=false})
end

function Call.stage(g,index,parts)
  local self=g.stage
  local lg=love.graphics
  advance(self)
  lg.setColor(1,1,1)
  if index==2 then
    lg.draw(image(self,"device",function()
      return Art.screen(g.cart,device,11,14,g.player.gender=="girl" and 6 or 7)
    end),0,0)
    return
  end
  lg.draw(image(self,"noise",function() return Art.screen(g.cart,device,8,13,0) end),0,0)
  local top,rows=self.wide and 0 or 7,self.wide and 24 or 12
  for i=0,3 do
    local panel=self.panels[i]
    if panel then
      for _,kind in ipairs({"scene","picture"}) do
        lg.draw(image(self,kind..i,function()
          return Art.tiles(g.cart,path,panel[kind],kind=="scene" and panel.sky or panel.palette,16,rows,{first=top*16})
        end),panel.x,panel.y)
      end
      local x,y=panel.x+64,panel.y+(self.wide and 104 or 48)
      if panel.eyes then panel.part(0,panel.eyes,x,y) end
      if panel.mouth then panel.part(1,panel.mouth,x,y) end
    end
  end
  for i=0,3 do
    local panel=self.panels[i]
    if panel then
      -- 0x021b7380
      label(g,panel.name,i%2*128+16,floor(i/2)*96+9)
    end
  end
  local talker=self.speaker and self.panels[self.speaker]
  if talker then
    self.wave=self.wave or moving(device,20,22,24,3,g)
    lg.setColor(1,1,1)
    self.wave(0,floor((g.time-self.spoke)*60+1e-6),
      floor(g.font:width(talker.name)/2)+self.speaker%2*128+80,floor(self.speaker/2)*96+16)
  end
  if g.mode=="dialogue" then parts.message(g,g.page,g:printing() and floor(g.printTime*g.printRate) or nil) end
end

return Call
