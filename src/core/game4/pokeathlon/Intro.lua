-- What comes before an event: its banner zooms in, then the player may read
-- the rules and the controls (pokeathlon_event_intro.c).
-- On a pad A starts, left and right turn the pages and B goes back.
local Data=require("src.core.game4.pokeathlon.Data")
local Save=require("src.core.game4.pokeathlon.Save")
local floor=math.floor
local g=love and love.graphics
local Intro={}
Intro.__index=Intro
local path="a/2/1/9"
Intro.music=1136
-- When the music of the title reaches its marks: it steers the pictures.
local zoomAt,shownAt,zoomTime=45,93,14
-- Touch areas: left, right, top, bottom and the page they open.
local areas={
  details={{184,256,0,40,"rules"},{192,256,152,184,"start"}},
  rules={{144,200,0,40,"controls"},{200,256,0,40,"details"}},
  controls={{144,200,0,40,"rules"},{200,256,0,40,"details"}},
}
local keys={details={z="start",right="rules"},rules={right="controls",z="controls",left="details",x="details"},
  controls={left="rules",z="details",x="details"}}

-- The event's banner with its name and place, down by y pixels and larger by
-- zoom around the middle of the screen.
function Intro.banner(ui,event,y,zoom)
  g.push()
  g.translate(128,96);g.scale(zoom or 1);g.translate(-128,y-96)
  g.draw(ui:image(path,event+12,event+22,11),0,0)
  ui:message(309,166+event,nil,56,64,144,{font=ui.bold})
  ui:message(309,187+event,nil,32,104,192)
  g.pop()
end

-- The numbers in the words for a record: seconds or laps come with a tenth.
function Intro.record(event,score)
  local unit=event==0 and 30 or event==6 and 1024
  if unit then return {tostring(floor(score/unit)),tostring(floor(score%unit*10/unit))} end
  return {tostring(score)}
end

function Intro.new(ui,event,round)
  local self=setmetatable({ui=ui,event=event,round=round,page="details",at=0,hidden=true,
    -- Shown once every course has a record.
    recorded=ui.game.player.flags and ui.game.player.flags["239"] or false},Intro)
  self.art=ui:sprites(path,0,1,2,3)
  ui:dim(1,0)
  self.thread=coroutine.create(function()
    ui:music(Intro.music)
    ui:fade(0,1,"top")
    ui:hold(function() return self.at<zoomAt end)
    self.hidden,self.zoomed=false,self.at
    ui:hold(function() return self.at<shownAt end)
    self.moving=self.at
    ui:fade(0,12,"bottom")
    self.ready=true
    while self.page~="start" do
      if self.next then
        local page=self.next
        if page~="start" then
          ui:effect(ui.sounds.select)
          ui:fade(1,4)
          self.page,self.moving=page,self.at
          ui:fade(0,4)
        else self.page="start" end
        self.next=nil
      else coroutine.yield() end
    end
    ui:effect(round==1 and 2276 or 2262)
    ui:fadeMusic(24)
    self.page="details"
    ui:fade(1,24)
  end)
  return self
end

function Intro:tick() self.at=self.at+1 end
function Intro:key(key)
  if self.ready and not self.next then self.next=keys[self.page] and keys[self.page][key] end
end
function Intro:touch(x,y)
  if not self.ready or self.next then return end
  for _,a in ipairs(areas[self.page] or {}) do
    if x>=a[1] and x<a[2] and y>=a[3] and y<a[4] then self.next=a[5] end
  end
end

function Intro:top()
  local ui,event=self.ui,self.event
  if self.page~="details" then
    g.draw(ui:image(path,event+42,event+52,event+32),0,0)
    return
  end
  g.draw(ui:image(path,5,self.recorded and 10 or 9,4),0,0)
  if self.recorded then
    local record=Save.record(ui.player,event)
    if not record or record==Data.noRecord then record=0 end
    ui:message(309,176,nil,40,144,176)
    ui:message(309,177+event,Intro.record(event,record),40,160,176)
  end
  if not self.hidden then
    local n=math.max(1,math.min(zoomTime,self.at-self.zoomed))
    Intro.banner(ui,event,self.recorded and 0 or 32,zoomTime/n)
  end
  ui:message(309,239,{tostring(self.round)},72,self.recorded and 24 or 40,112)
end

function Intro:bottom()
  local ui,event,page=self.ui,self.event,self.page
  local pale={colors=ui:palette(path,4),bank=3,font=ui.bold}
  g.draw(ui:image(path,5,page=="details" and 6 or 7,4),0,0)
  if page=="details" then
    g.draw(ui:image(path,5,8,4),0,0)
    ui:message(309,197,nil,56,16,112)
    ui:write(ui:text(309,198+event),32,48)
    ui:message(309,208,nil,56,104,112)
    ui:write(ui:text(309,209+event*3),32,136)
    ui:message(309,240,nil,192,12,56,pale)
    self.art:draw(5,ui.tick,32,24);self.art:draw(4,ui.tick,32,112)
    self.art:draw(6+event,self.moving and self:mascot() or 0,208,112)
    if self.moving then self.art:draw(16,ui.tick,226,180) end
    return
  end
  local rules=page=="rules"
  ui:message(309,rules and 244 or 245,nil,40,8,96)
  ui:message(309,rules and 242 or 241,nil,152,12,40,pale)
  ui:message(309,243,nil,208,12,40,pale)
  ui:write(ui:text(309,event*3+(rules and 210 or 211)),16,40)
  if rules then self.art:draw(5,ui.tick,16,16)
  else
    self.art:draw(4,ui.tick,16,16)
    self.art:draw(6+event,self:mascot(),200,160)
  end
end
-- Its sequence starts over whenever it has ended.
function Intro:mascot() return (self.at-self.moving)%math.max(1,math.ceil(self.art:length(6+self.event))) end

return Intro
