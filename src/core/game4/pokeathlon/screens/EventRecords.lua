-- The five best results of each event (pokeathlon_event_record.c). A goal of
-- the game's own stands among them until the player's are better.
local Data=require("src.core.game4.pokeathlon.Data")
local Records=require("src.core.game4.pokeathlon.Records")
local Save=require("src.core.game4.pokeathlon.Save")
local UiArt=require("src.core.game4.UiArt")
local floor=math.floor
local g=love and love.graphics
local Screen={}
Screen.__index=Screen
local mode,back=-1,10
-- Whose goal it is: the first three partners of Johto.
local rivals={152,155,158}
-- Where each rank's result stands, alone and with friends.
local rows={[false]={{16,4},{17,9},{18,13},{19,17},{20,21}},[true]={{16,6},{17,10},{18,14},{19,18},{20,22}}}

-- The five entries to show, and whether one of them is really the player's
-- first.
function Screen.entries(cart,p,event)
  local top,out,goal=Save.event(p,event).top,{},Data.target(cart,event)
  local placed=false
  for i=1,5 do
    local own=top[placed and i-1 or i]
    if not placed and not (own and Save.beats(event,goal,own.score)) then
      out[i],placed={score=goal,mons=rivals},true
    else out[i]=own end
  end
  return out,top[1]~=nil and Save.beats(event,goal,top[1].score)
end

function Screen.new(ui)
  local cart,p=ui.cart,ui.player
  local self=setmetatable({ui=ui,cursor=0,column=0,event=0,link=false,own={},lists={},trophy={}},Screen)
  for event=0,9 do
    self.lists[event],self.own[event]=Screen.entries(cart,p,event)
    self.trophy[event]=Records.event(cart,p,event)
  end
  return Records.screen(self)
end

function Screen:go(to,touch)
  if to==self.cursor then self.touched=touch or self.touched;return end
  self.cursor,self.touched=to,touch
  self.ui:effect(self.ui.sounds.select)
  if to>=0 and to<10 then self.event,self.column=to,to%5 end
end
function Screen:switch()
  self.link,self.event=not self.link,nil
  self.ui:effect(self.ui.sounds.select)
end
function Screen:key(key)
  local at=self.cursor
  if key=="x" or key=="z" and at==back then self.left=true
  elseif key=="z" then if at==mode then self:switch() end
  elseif at==mode then if key=="down" then self:go(self.column) end
  elseif at==back then if key=="up" then self:go(self.column+5) end
  else
    local by=({left=-1,right=1,up=-5,down=5})[key]
    if by then self:go(math.max(mode,math.min(back,at+by))) end
  end
end
function Screen:touch(x,y)
  if Records.onReturn(x,y) then self:go(back,true);self.left=true
  elseif x>=192 and y<32 then self:go(mode,true);self.touched=true;self:switch()
  elseif x>=8 and x<248 and (y>=48 and y<96 or y>=112 and y<160) then
    self:go(floor((x-8)/48)+(y>=112 and 5 or 0),true)
  end
end

-- The background and the pictures of the events, in the colours of one mode.
local function art(ui,link)
  local key="eventRecords"..(link and 2 or 1)
  if not ui.shared[key] then
    -- Colours 16 to 31 are of the mode, though the file has one set for each.
    local pal=UiArt.member(ui.cart,Records.path,51)
    local bank=link and 2 or 1
    local sections=require("src.import.gen5.Binary").sections(pal,"RLCN")
    local at=(sections.TTLP or sections.PLTT or {}).dataOffset+16
    pal=pal:sub(1,at+32)..pal:sub(at+bank*32+1,at+bank*32+32)..pal:sub(at+65)
    ui.shared[key]={bottom=UiArt.screen(ui.cart,Records.path,52,53,pal),top=UiArt.screen(ui.cart,Records.path,52,54,pal),
      icons=UiArt.tiles(ui.cart,Records.path,55,pal,60,12)}
  end
  return ui.shared[key]
end
local function picture(ui,event,lit,x,y,link)
  local key="eventRecordQuads"
  local quads=ui.shared[key]
  if not quads then
    quads={}
    for i=0,19 do quads[i]=g.newQuad(i%10*48,floor(i/10)*48,48,48,480,96) end
    ui.shared[key]=quads
  end
  g.draw(art(ui,link).icons,quads[event+(lit and 10 or 0)],x,y)
end

function Screen:bottom()
  local ui=self.ui
  g.draw(art(ui,self.link).bottom,0,0)
  local cursor=Records.cursor(ui)
  for event=0,9 do
    local col,row=event%5,floor(event/5)
    picture(ui,event,self.link or self.own[event],(1+6*col)*8,(6+8*row)*8,self.link)
    if not self.link then
      if self.trophy[event] then cursor:draw(4,ui.tick,32+48*col,72+64*row) end
      if self.own[event] then cursor:draw(16,0,32+48*col,72+64*row) end
    end
  end
  Records.write(ui,self.link and 56 or 55,nil,0,1,1)
  Records.write(ui,self.link and 111 or 110,nil,28,1,0,4,{align="center"})
  if self.event then
    Records.write(ui,62,{ui:text(313,20+self.event)},0,20,1,1)
    Records.write(ui,54,{("%7d"):format(self.link and 0 or Save.event(ui.player,self.event).times)},0,22,1)
  else Records.write(ui,63,nil,0,20,1,1) end
  Records.back(ui)
  local at,touched=self.cursor,self.touched and 1 or 0
  if at==mode then cursor:draw(12+touched,ui.tick,224,16)
  elseif at==back then cursor:draw(12+touched,ui.tick,224,176)
  else cursor:draw(10+touched,ui.tick,32+48*(at%5),72+64*floor(at/5)) end
end

function Screen:top()
  local ui,event,link=self.ui,self.event,self.link
  g.draw(art(ui,link).top,0,0)
  if not event then Records.write(ui,64,nil,1,0,0,1);return end
  local own=self.own[event]
  picture(ui,event,link or own,26*8,0,link)
  Records.write(ui,65+event,nil,1,0,0,1)
  for i,at in ipairs(rows[link]) do
    local entry=not link and self.lists[event][i]
    local down=i==1 and not link and 1 or 0
    if entry then
      ui:write(Screen.value(ui,event,entry.score),at[1]*8,at[2]*8+down)
      for slot=3,1,-1 do
        local species,form=Save.unpacked(entry.mons[slot])
        -- The best three move faster.
        ui:icon({species=species,form=form},44+24*(slot-1)+8*(i-1),28+32*(i-1),ui.tick/30*(i==1 and 1.5 or 1))
      end
    else Records.write(ui,96+event,nil,at[1],at[2],0,down) end
  end
  if link then Records.write(ui,75,nil,1,2);return end
  if own then
    ui:sprites(Records.path,12,13,14,15):draw(0,ui.tick,232,48)
    Records.write(ui,107,{("%3d"):format(Save.best(ui.player,event))},17,6)
    Records.write(ui,106,nil,20,6)
  end
  if Records.goals(ui.player) and not self.trophy[event] then Records.write(ui,76+event,nil,1,2)
  elseif own or Records.goals(ui.player) then Records.write(ui,108,{ui.player.name},1,2)
  else Records.write(ui,109,nil,1,2) end
end
function Screen.value(ui,event,score)
  if event==0 then return ui:text(314,86,{("%3d"):format(score/30),tostring(floor(score%30*10/30))}) end
  if event==6 then return ui:text(314,92,{("%3d"):format(score/1024),tostring(floor(score%1024*10/1024))}) end
  return ui:text(314,86+event,{("%3d"):format(score)})
end

return Screen
