-- src/application/vs_recorder/vs_recorder_number_pad.c
local Net = require("src.core.game4.recorder.Net")
local Page = require("src.core.game4.frontier.Page")
local Video = require("src.core.game4.recorder.Video")
local Pad = {}
local yield,floor=coroutine.yield,math.floor
local press=1403
local groups,starts={2,5,5},{[0]=56,12,0,0}
local total=12
local EXIT,OK=10,11

local function group(at)
  local last=0
  for i,n in ipairs(groups) do
    last=last+n
    if at<=last then return i end
  end
  return 0
end

-- src/application/vs_recorder/vs_recorder_number_pad.c:775
local function layout(at)
  local now=group(at)
  local x,out,dashes=starts[now],{},{}
  for i=1,total do
    local mine=group(i)==now
    local first=i==1 or group(i-1)~=group(i)
    x=x+((i==1 or mine and first) and 20 or mine and 32 or 8)
    out[i]=x
    if i<total and group(i+1)~=group(i) then
      x=x+((mine and not first) and 20 or 8)
      dashes[#dashes+1]=x
    end
  end
  return out,dashes
end

local function key(i)
  if i>=EXIT then return i==EXIT and 80 or 176,168 end
  return 32+48*(i%5),80+48*floor(i/5)
end

local function draw(self)
  local pad,art=self.pad,self.art
  local sheet=art:sprite("pad")
  local now=group(pad.at)
  for i=1,total do
    sheet.draw((pad.digits[i] and pad.digits[i]+1 or 0)+(group(i)==now and 0 or 11),0,floor(pad.x[i]),24)
  end
  for _,x in ipairs(pad.dashes) do sheet.draw(22,0,floor(x),24) end
  local keys=art:sprite("keys")
  if pad.at<=total and not pad.moving then keys.draw(0,self.time,pad.x[pad.at],40) end
  if pad.hit then
    local x,y=key(pad.hit)
    keys.draw(3,self.time-pad.since,x,y-8)
  elseif self.keyed then
    local x,y=key(pad.on)
    keys.draw(pad.on>=EXIT and 2 or 1,self.time,x,y-(pad.on>=EXIT and 0 or 8))
  end
end

local function go(self,at)
  local pad=self.pad
  local before,old=group(pad.at),pad.x
  pad.at=at
  local x,dashes=layout(at)
  if group(at)~=before then
    local was=pad.dashes
    pad.moving=true
    pad.x,pad.dashes={},{}
    for i=1,total do pad.x[i]=(old[i]+x[i])/2 end
    for i=1,#dashes do pad.dashes[i]=(was[i]+dashes[i])/2 end
    yield()
    pad.moving=nil
  end
  pad.x,pad.dashes=x,dashes
end

local function step(self,to)
  local col,row=to%5,floor(to/5)
  if to>=EXIT then col,row=to==EXIT and 1 or 3,2 end
  local keys=self.keys
  if keys.left or keys.right then
    if row==2 then return to==EXIT and OK or EXIT end
    return row*5+(col+(keys.left and -1 or 1))%5
  end
  row=(row+(keys.up and -1 or 1))%3
  return row==2 and (col<3 and EXIT or OK) or row*5+col
end

-- The number, or nothing.
local function enter(self)
  local pad=self.pad
  while true do
    yield()
    local keys,touch,hit=self.keys,self.keys.touch,nil
    if pad.hit and self.time-pad.since>8 then pad.hit=nil end
    if touch then
      self.keyed=nil
      for i=1,total do
        local wide=group(i)==group(pad.at)
        local dx,dy=wide and 16 or 4,wide and 16 or 8
        if Page.within(touch,pad.x[i]-dx,24-dy,pad.x[i]+dx,24+dy) then
          self:effect(press)
          go(self,i)
          break
        end
      end
      for i=0,OK do
        local x,y=key(i)
        local dx,dy=i>=EXIT and 48 or 20,i>=EXIT and 16 or 20
        if Page.within(touch,x-dx,y-dy,x+dx-1,y+dy) then hit=i end
      end
    elseif keys.up or keys.down or keys.left or keys.right then
      if self.keyed then pad.on=step(self,pad.on) end
      self.keyed=true
    elseif keys.a then
      if self.keyed then hit=pad.on end
      self.keyed=true
    elseif keys.b then hit=EXIT
    elseif keys.start then hit=OK end
    if hit then
      self:effect(press)
      if hit<EXIT then
        if pad.at<=total then
          pad.digits[pad.at],pad.hit,pad.since=hit,hit,self.time
          go(self,pad.at+1)
        end
      elseif hit==OK then
        local out={}
        for i=1,total do out[i]=pad.digits[i] or 0 end
        return table.concat(out)
      elseif pad.at>total then go(self,total)
      else
        pad.digits[pad.at]=nil
        if pad.at==1 then return end
        go(self,pad.at-1)
      end
    end
  end
end

function Pad.run(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local main,sub=self.main,self.sub
  Menu.away(self,true)
  local x,dashes=layout(1)
  self.pad={at=1,digits={},x=x,dashes=dashes,on=0}
  main.tiles,main.panel=54,43
  repeat
    local done=self:glaze(main,false)
    yield()
  until done
  main.front=function() draw(self) end
  main.buttons={{text=self:text(3),anim=0,sheet="exit",x=32,y=168},{text=self:text(111),anim=1,sheet="exit",x=128,y=168}}
  self:blend(main,"rows",0)
  sub.notice=self.game.dualScreen and self:text(112) or nil
  local number=enter(self)
  sub.notice,main.front,main.buttons,self.pad=nil,nil,nil,nil
  repeat
    local done=self:glaze(main,true)
    yield()
  until done
  main.panel,main.tiles=nil,nil
  if number then
    local row,why=Net.wait(self,sub,117,function(videos) return videos:get(number) end)
    if row then
      self:flip(false)
      row.online=true
      Video.show(self,row)
    else Net.trouble(self,sub,why) end
  end
  Menu.home(self)
end
Pad.layout=layout

return Pad
