-- The page of My Video (vs_recorder_saved_video.c): what it is above, and below
-- the buttons for the owner's profile, to play it and to go back.
local Info = require("src.core.game4.recorder.Info")
local Save = require("src.core.game4.recorder.Save")
local Video = {}
local yield=coroutine.yield

local spots={first=2,
  {64,16,200,48,132,32,name="profile"},
  {88,64,168,112,126,88,name="play"},
  {80,152,176,184,96,168,name="exit"},
}
-- With one screen the buttons are under what there is to know.
local own={first=2,
  {12,156,96,188,24,171,name="profile"},
  {100,156,140,188,120,171,name="play"},
  {148,156,244,188,164,172,name="exit"},
}
local whole={{0,0,256,192,240,9,name="profile"}}

local function glaze(self,engines,out)
  repeat
    local done=true
    for _,engine in ipairs(engines) do done=self:glaze(engine,out) and done end
    if engines[2] then
      self.fadeLevel=math.max(0,math.min(16,self.fadeLevel+(out and 2 or -2)))
      self:blend(self.sub,"rows",self.fadeLevel)
    end
    yield()
  until done
end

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
        art:pill(12,156,84,self.sub.shown and self.label)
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
  glaze(self,{main},true)
  self.shownProfile=opening
  -- One screen has no buttons next to the profile.
  if not self.game.dualScreen then self.sub.cursor:hide() end
  if opening then Info.profile(self) else Info.video(self,Save.video(self.p)) end
  main.hiddenFront,main.front=main.front,nil
  glaze(self,{main},false)
  main.shown,main.front,main.hiddenFront=true,main.hiddenFront,nil
  button(self,self:text(opening and 122 or 121))
end

-- To the battle and back. True if it can't be played.
local function start(self)
  local Playback=require("src.core.game4.recorder.Playback")
  self:dim(true)
  yield()
  self.sub.cursor:hide()
  local why=Playback.refuse(self.game,Save.video(self.p),yield)
  if not why then
    self:hush(false)
    self.child=Playback.new(self.game,Save.video(self.p))
    yield()
    self:hush(true)
  end
  if self.shownProfile then
    self.shownProfile=false
    Info.video(self,Save.video(self.p))
    button(self,self:text(121))
  end
  self.main.notice=why
  self:dim(false)
end

function Video.run(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local main,sub=self.main,self.sub
  Menu.away(self)
  self.fadeLevel,self.shownProfile,self.alone=16,false,alone
  sub.button={text=self:text(3),anim=0,sheet="exit",x=80,y=168}
  sub.panel=6
  Info.video(self,Save.video(self.p))
  local front=main.front
  main.front=nil
  button(self,self:text(121))
  self:wait(2)
  glaze(self,{main,sub},false)
  main.front=front
  shown(self,true)
  self.at=nil
  while true do
    yield()
    if main.notice then
      if self:any() then main.notice=nil end
    else
      local single=not self.game.dualScreen
      local list=single and (self.shownProfile and whole or own) or spots
      if self.shownProfile and self.keys.b then self.at=1 self.keys={a=true} end
      local what=self:press(list)
      if what=="profile" then profile(self)
      elseif what=="play" then start(self)
      elseif what=="exit" then break end
    end
  end
  shown(self,false)
  if self.keyed then sub.cursor:hide() end
  main.front=nil
  yield()
  glaze(self,{main,sub},true)
  sub.button=nil
  self.shownProfile=nil
  Menu.home(self)
end

return Video
