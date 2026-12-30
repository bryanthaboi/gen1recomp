-- The page of a video (vs_recorder_saved_video.c): what it is above, and below
-- the buttons for the owner's profile, to play it and to go back. One that comes
-- from the server can be saved.
local Info = require("src.core.game4.recorder.Info")
local Keep = require("src.core.game4.recorder.Keep")
local Net = require("src.core.game4.recorder.Net")
local Save = require("src.core.game4.recorder.Save")
local Video = {}
local yield=coroutine.yield

local spots={first=2,
  {64,16,200,48,132,32,name="profile"},
  {88,64,168,112,126,88,name="play"},
  {80,152,176,184,96,168,name="exit"},
}
local found={first=2,spots[1],spots[2],
  {128,152,224,184,144,168,name="save"},
  {32,152,128,184,48,168,name="exit"},
}
local foundOwn={first=2,
  {4,156,88,188,16,171,name="profile"},
  {90,156,126,188,108,171,name="play"},
  {128,156,190,188,140,171,name="save"},
  {192,156,252,188,204,171,name="exit"},
}
-- With one screen the buttons are under what there is to know.
local own={first=2,
  {12,156,96,188,24,171,name="profile"},
  {100,156,140,188,120,171,name="play"},
  {148,156,244,188,164,172,name="exit"},
}
local whole={{0,0,256,192,240,9,name="profile"}}

local function button(self,label)
  self.sub.lines={function(art) art:middle(label,64,24,128) end}
  self.label=label
end

local function play(g,ink)
  g.setColor(ink[14])
  g.polygon("fill",111,161,111,181,133,171)
  g.setColor(ink[12])
  g.polygon("fill",113,164,113,178,128,171)
end

-- Both on one screen. The upper one's top is empty and its last line only says
-- that the video has no number.
local function alone(self,g)
  local main,art=self.main,self.art
  self:backdrop(g,main)
  if self.shownProfile then
    self:panel(g,main)
    self:swing(g,main)
    self:lines(g,main)
    if main.shown then
      self:front(g,main)
      art:with(main.tint.words,nil,function() art:middle(self.label,32,1,192) end)
    end
  else
    self.part=self.part or g.newQuad(0,0,256,166,256,192)
    g.push()
    g.translate(0,-14)
    self:panel(g,main,self.part)
    g.pop()
    self:swing(g,main)
    g.push()
    g.translate(0,-14)
    if main.shown then
      g.setScissor(0,0,512,2*152)
      self:lines(g,main)
      g.setScissor()
      self:front(g,main)
    end
    g.pop()
    if self.fadeLevel<16 then
      art:with(self.sub.tint.rows,nil,function()
        local label=self.sub.shown and self.label
        if self.subject.online then
          art:pill(4,156,84,label)
          art:pill(90,156,36,nil,function(...)
            g.push()
            g.translate(-12,0)
            play(...)
            g.pop()
          end)
          art:pill(128,156,62,self:text(94))
          art:pill(192,156,60,self:text(3))
          return
        end
        art:pill(12,156,84,label)
        art:pill(100,156,40,nil,play)
        art:sprite("exit").draw(0,0,148,172,1)
        art:write(self:text(3),184,164,14,13,true)
      end)
    end
  end
  self:notice(g,main)
  self:dots(g,self.sub)
end

local function shown(self,on) self.main.shown,self.sub.shown=on,on end

local function profile(self)
  local main=self.main
  local opening=not self.shownProfile
  main.shown,main.front=false,nil
  yield()
  self:veil({main},true)
  self.shownProfile=opening
  -- One screen has no buttons next to the profile.
  if not self.game.dualScreen then self.sub.cursor:hide() end
  if opening then Info.profile(self,self.subject) else Info.video(self,self.subject) end
  main.hiddenFront,main.front=main.front,nil
  self:veil({main},false)
  main.shown,main.front,main.hiddenFront=true,main.hiddenFront,nil
  button(self,self:text(opening and 122 or 121))
end

-- The battle itself, when only a list spoke of it. False if it can't be had.
local function fetch(self)
  local subject=self.subject
  if subject.video then return true end
  local row,why=Net.wait(self,self.main,117,function(videos) return videos:get(subject.number) end)
  if row then
    subject.video=row.video
    return true
  end
  Net.trouble(self,self.main,why)
  return false
end

-- To the battle and back.
local function start(self)
  local Playback=require("src.core.game4.recorder.Playback")
  self:dim(true)
  yield()
  self.sub.cursor:hide()
  local why=Playback.refuse(self.game,self.subject.video,yield)
  if not why then
    self:hush(false)
    self.child=Playback.new(self.game,self.subject.video)
    yield()
    self:hush(true)
  end
  if self.shownProfile then
    self.shownProfile=false
    Info.video(self,self.subject)
    button(self,self:text(121))
  end
  self.main.notice=why
  self:dim(false)
end

local function saved(self)
  local main,sub=self.main,self.sub
  shown(self,false)
  local front,label=main.front,sub.lines
  main.front=nil
  yield()
  self:veil({main,sub},true)
  local panel,buttons=sub.panel,sub.buttons
  sub.panel,sub.buttons=nil,nil
  local kept=Keep.run(self,self.subject)
  if kept then return true end
  sub.panel,sub.buttons,sub.lines=panel,buttons,label
  self:veil({main,sub},false)
  main.front=front
  shown(self,true)
end

-- What it is shown in front of has faded, and nothing is there afterwards
-- either. True once it was saved.
function Video.show(self,subject)
  local main,sub=self.main,self.sub
  local before,kept=self.alone,false
  self.subject=subject
  self.fadeLevel,self.shownProfile,self.alone=16,false,alone
  if subject.online then
    sub.buttons={{text=self:text(3),anim=0,sheet="exit",x=32,y=168},{text=self:text(94),anim=3,sheet="exit",x=128,y=168}}
  else sub.buttons={{text=self:text(3),anim=0,sheet="exit",x=80,y=168}} end
  sub.panel=6
  Info.video(self,subject)
  local front=main.front
  main.front=nil
  button(self,self:text(121))
  self:wait(2)
  self:veil({main,sub},false)
  main.front=front
  shown(self,true)
  self.at=nil
  while true do
    yield()
    if main.notice then
      if self:any() then main.notice=nil end
    else
      local single=not self.game.dualScreen
      local list=subject.online and (single and foundOwn or found) or single and own or spots
      if self.shownProfile and single then list=whole end
      if self.shownProfile and self.keys.b then self.at=1 self.keys={a=true} end
      local what=self:press(list)
      if what=="profile" then profile(self)
      elseif what=="play" then
        if fetch(self) then start(self) end
      elseif what=="save" then
        if fetch(self) and saved(self) then
          kept=true
          break
        end
      elseif what=="exit" then break end
    end
  end
  if not kept then
    shown(self,false)
    if self.keyed then sub.cursor:hide() end
    main.front=nil
    yield()
    self:veil({main,sub},true)
  end
  main.panel,main.front,main.lines=nil,nil,{}
  sub.panel,sub.buttons,sub.lines=nil,nil,{}
  self.shownProfile,self.subject,self.alone=nil,nil,before
  return kept
end

function Video.run(self)
  local Menu=require("src.core.game4.recorder.Menu")
  Menu.away(self)
  Video.show(self,Save.subject(self.p,self.selection))
  Menu.home(self)
end

return Video
