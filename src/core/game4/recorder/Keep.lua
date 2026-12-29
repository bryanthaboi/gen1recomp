-- src/application/vs_recorder/vs_recorder_video_list.c:1560
local Delete = require("src.core.game4.recorder.Delete")
local Link = require("src.core.game4.global.Link")
local Net = require("src.core.game4.recorder.Net")
local Save = require("src.core.game4.recorder.Save")
local Keep = {}
local yield=coroutine.yield

local function spots(lift)
  local out={}
  for i=0,3 do out[i+1]={50,25+36*i-lift,210,57+36*i-lift,66,41+36*i,name=i+1} end
  return out
end
local whole,lifted=spots(0),spots(22)

-- With one screen the places move up, clear of the question.
local function alone(self,g)
  local sub=self.sub
  self:backdrop(g,sub)
  g.push()
  g.translate(0,-22)
  self:rows(g,sub)
  self:dots(g,sub)
  g.pop()
  self:notice(g,self.main)
end

local function blend(self,out)
  for level=2,16,2 do
    self:blend(self.sub,"rows",out and level or 16-level)
    yield()
  end
end

-- True when the video is in the save.
function Keep.run(self,subject)
  local main,sub,before=self.main,self.sub,self.alone
  local kept=false
  if Save.has(self.p,subject.number) then
    Net.tell(self,main,277)
    return false
  end
  self.alone=alone
  while true do
    sub.buttons={}
    for i=1,4 do
      local owner=Save.subject(self.p,i)
      sub.buttons[i]={text=owner and self:text(7,owner.name) or self:text(i==4 and 3 or 8),anim=i==4 and 1 or 0,
        sheet="slot",x=50,y=5+36*i}
    end
    blend(self,false)
    main.notice=self:text(100,subject.name)
    self.at=nil
    local slot
    repeat
      yield()
      slot=self:press(self.game.dualScreen and whole or lifted)
    until slot
    if self.keyed then sub.cursor:hide() end
    main.notice=nil
    blend(self,true)
    sub.buttons=nil
    if slot==4 then break end
    local owner=Save.subject(self.p,slot)
    if not owner or Delete.question(self,self:text(102,owner.name)) then
      main.notice=self:text(278)
      self:wait(2)
      kept=Save.put(self.p,slot,subject,function() return Link.write(self.game) end)
      self:effect(kept and 1399 or 1404)
      Net.tell(self,main,kept and 281 or 229)
      break
    end
    sub.cursor:hide()
  end
  sub.cursor:hide()
  self.alone=before
  return kept
end

return Keep
