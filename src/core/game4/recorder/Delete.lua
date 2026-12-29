-- Deletes a video after asking twice (vs_recorder_delete.c). As with all else
-- the save is only written when the player saves.
local Save = require("src.core.game4.recorder.Save")
local Delete = {}
local yield=coroutine.yield

-- Buttons begin at NO, for those who press A too often.
local spots={first=2,{32,40,120,72,76,56,name="yes"},{144,40,232,72,188,56,name="no"}}

-- The question stands at the bottom, clear of YES and NO.
local function alone(self,g)
  self:paint(g,self.sub)
  self:notice(g,self.main)
end

local function ask(self)
  repeat
    yield()
    local answer=self:press(spots)
    if answer then return answer=="yes" end
  until false
end

-- Puts YES and NO on the touch screen, and answers. again is a second question.
function Delete.question(self,text,again)
  local main,sub,before=self.main,self.sub,self.alone
  self.alone=alone
  sub.panel=84
  sub.lines={function(art)
    art:middle(self:text(130),32,48,80)
    art:middle(self:text(131),144,48,80)
  end}
  self:wait(1)
  repeat
    local done=self:glaze(sub,false)
    yield()
  until done
  sub.shown=true
  main.notice=text
  self.at=nil
  local sure=ask(self)
  if sure and again then
    main.notice=again
    self.at=nil
    sub.cursor:hide()
    sure=ask(self)
  end
  if self.keyed then sub.cursor:hide() end
  if not sure then main.notice=nil end
  yield()
  sub.shown=false
  yield()
  repeat
    local done=self:glaze(sub,true)
    yield()
  until done
  self.alone=before
  return sure
end

function Delete.run(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local main,sub=self.main,self.sub
  Menu.away(self)
  self.alone=alone
  if Delete.question(self,self:text(282,Save.subject(self.p,self.selection).name),self:text(283)) then
    Save.delete(self.p,self.selection)
    main.notice=self:text(285)
    repeat yield() until self:any()
    main.notice=nil
  end
  sub.cursor:hide()
  yield()
  Menu.home(self)
end

return Delete
