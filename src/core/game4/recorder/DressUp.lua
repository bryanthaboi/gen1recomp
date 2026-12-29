-- src/application/vs_recorder/vs_recorder_dress_up.c
local Info = require("src.core.game4.recorder.Info")
local Mail = require("src.core.game4.Mail")
local Net = require("src.core.game4.recorder.Net")
local Search = require("src.core.game4.recorder.Search")
local Wall = require("src.core.game4.DressUp")
local DressUp = {}
local yield=coroutine.yield
local moved=1394

local send={first=2,
  {32,152,128,184,48,168,name="exit"},
  {128,152,224,184,144,168,name="send"},
  {32,152,128,184,48,168,name="exit"},
}
local view={first=3,
  {56,16,200,48,132,32,name="profile"},
  {24,72,72,104,48,88,name="previous"},
  {184,72,232,104,208,88,name="next"},
  {80,152,176,184,96,168,name="exit"},
}
-- With one screen the buttons are on the frame, left and right of the photo.
local viewAlone={first=3,
  {188,16,252,62,220,39,name="profile"},
  {12,64,60,94,36,79,name="previous"},
  {196,64,244,94,220,79,name="next"},
  {188,112,252,142,220,127,name="exit"},
}
local sendAlone={first=2,
  {4,112,68,142,36,127,name="exit"},
  {188,112,252,142,220,127,name="send"},
  {4,112,68,142,36,127,name="exit"},
}
local whole={{0,0,256,192,240,9,name="profile"}}

-- src/application/vs_recorder/vs_recorder_dress_up.c:1333
local function photo(self,subject)
  local picture=subject.photo
  local caption=self:text(56,subject.name,Mail.word(self.cart,picture.word) or "")
  local rows={}
  for line in (caption.."\n"):gmatch("(.-)\n") do rows[#rows+1]=line end
  self.main.panel=35
  self.main.lines={function(art)
    for i=1,math.min(2,#rows) do art:middle(rows[i],64,136+16*i,128) end
  end}
  self.main.front=function(g)
    g.setScissor(2*72,2*16,2*112,2*128)
    Wall.paint(self,picture)
    g.setScissor()
  end
end

local function arrow(g,ink,x,way)
  g.setColor(ink[14])
  g.polygon("fill",x-8*way,69,x-8*way,89,x+10*way,79)
end

local function alone(self,g)
  local main,art=self.main,self.art
  self:paint(g,main)
  if main.shown and self.shownProfile then
    art:with(main.tint.words,nil,function() art:middle(self:text(122),32,1,192) end)
  elseif main.shown then
    art:with(self.sub.tint.rows,nil,function()
      if self.sending then
        art:pill(4,112,64,self:text(3))
        art:pill(188,112,64,self:text(53))
      else
        art:pill(188,16,64,(self:text(121):gsub(" ","\n",1)),nil,46)
        art:pill(188,112,64,self:text(3))
        if self.several then
          art:pill(12,64,48,nil,function(gg,ink) arrow(gg,ink,36,-1) end)
          art:pill(196,64,48,nil,function(gg,ink) arrow(gg,ink,220,1) end)
        end
      end
    end)
    self:dots(g,self.sub)
  end
end

-- src/application/vs_recorder/vs_recorder_dress_up.c:478
function DressUp.send(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local picture=Wall.saved(self.p,0)
  Menu.away(self)
  self.alone,self.sending=alone,true
  photo(self,{photo=picture,name=self.p.name})
  self:unfold(37,{{text=self:text(3),anim=0,sheet="exit",x=32,y=168},{text=self:text(53),anim=4,sheet="exit",x=128,y=168}})
  local what
  repeat
    yield()
    what=self:press(self.game.dualScreen and send or sendAlone)
  until what
  self:fold()
  self.alone,self.sending=nil,nil
  if what=="send" then
    local out={species=picture.species,form=picture.form or 0,gender=picture.gender,shiny=picture.shiny or nil,x=picture.x,
      y=picture.y,backdrop=picture.backdrop,word=picture.word or Mail.none,rank=picture.rank,items={}}
    for i,item in ipairs(picture.items) do out.items[i]={id=item.id,x=item.x,y=item.y} end
    local ok,why=Net.wait(self,self.main,286,function() return Net.photos(self,"dressup"):send(out,Info.card(self.p)) end)
    if not ok then Net.trouble(self,self.main,why,291) end
  end
  Menu.home(self)
end

local function turn(self,subject)
  self:turn({self.main},true)
  if self.shownProfile then Info.profile(self,subject) else photo(self,subject) end
  self:turn({self.main},false)
end

-- src/application/vs_recorder/vs_recorder_dress_up.c:943
local function show(self,list)
  local at=1
  self.alone,self.shownProfile,self.several=alone,false,#list>1
  photo(self,list[at])
  self:unfold(36,{Search.exit(self)},{function(art) art:middle(self:text(self.shownProfile and 122 or 121),64,24,128) end})
  while true do
    yield()
    local single=not self.game.dualScreen
    local spots=single and (self.shownProfile and whole or viewAlone) or view
    if self.shownProfile and self.keys.b then self.at=1 self.keys={a=true} end
    if not self.shownProfile and #list>1 and (self.keys.left or self.keys.right) then
      local way=self.keys.left and "previous" or "next"
      self.keys={}
      self:effect(moved)
      self.step=way
    end
    local what=self.step or self:press(spots)
    self.step=nil
    if what=="exit" then break
    elseif what=="profile" then
      self.shownProfile=not self.shownProfile
      if single then self.sub.cursor:hide() end
      turn(self,list[at])
    elseif what and #list>1 then
      at=(at-1+(what=="next" and 1 or -1))%#list+1
      turn(self,list[at])
    end
  end
  self:fold()
  self.alone,self.shownProfile,self.several=nil,nil,nil
end

-- src/application/vs_recorder/vs_recorder_dress_up.c:664
function DressUp.view(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local main=self.main
  Menu.away(self)
  self.player=self.p
  while true do
    self.fadeLevel=0
    self:blend(self.sub,"rows",0)
    self.alone=Search.only
    main.notice=self.game.dualScreen and self:text(114) or nil
    local wanted=Search.letters(self)
    main.notice,self.alone=nil,nil
    if not wanted then break end
    local list,why=Net.wait(self,main,287,function() return Net.photos(self,"dressup"):list({species=wanted}) end)
    if not list then
      Net.trouble(self,main,why)
      break
    elseif #list==0 then Net.tell(self,main,293)
    else show(self,list) end
  end
  self.player=nil
  Menu.home(self)
end

function DressUp.run(self) DressUp[self.selection](self) end

return DressUp
