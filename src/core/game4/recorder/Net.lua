-- src/application/vs_recorder/vs_recorder_net.c
local Link = require("src.core.game4.global.Link")
local Videos = require("src.online.global.Videos")
local Photos = require("src.online.global.Photos")
local Rankings = require("src.online.global.Rankings")
local Net = {}
local yield=coroutine.yield
local busy,arrived,nothing=1405,1399,1404

local troubles={rate_limited=239,gone=238,corrupted=227,same=127,offline=266}

function Net.videos(self)
  self.net=self.net or Videos.new(Link.terminal(self.game),4,self.game)
  return self.net
end

function Net.photos(self,board)
  self.boards=self.boards or {}
  self.boards[board]=self.boards[board] or Photos.new(Link.terminal(self.game),4,self.game,board)
  return self.boards[board]
end

function Net.rankings(self)
  self.boards=self.boards or {}
  self.boards.rankings=self.boards.rankings or Rankings.new(Link.terminal(self.game),self.game)
  return self.boards.rankings
end

function Net.quiet(self) if self.audio and self.audio.stopEffect then self.audio:stopEffect(busy) end end

-- Says what is going on while run waits for the server.
function Net.wait(self,engine,text,run)
  local cursor=engine.cursor
  engine.notice=self:text(text)
  cursor.radius=24
  cursor:show(128,96)
  self:effect(busy)
  yield()
  local a,b,c=run(Net.videos(self))
  Net.quiet(self)
  self:effect(a and arrived or nothing)
  cursor:hide()
  cursor.radius=15
  engine.notice=nil
  return a,b,c
end

-- A message that stays until something is pressed.
function Net.tell(self,engine,text)
  engine.notice=type(text)=="string" and text or self:text(text)
  repeat yield() until self:any()
  engine.notice=nil
end

function Net.trouble(self,engine,why,same) Net.tell(self,engine,why=="same" and same or troubles[why] or 239) end

-- Lets frames go by while a battle is looked through.
function Net.breath()
  local since=os.clock()
  return function()
    if os.clock()-since<0.02 then return end
    yield()
    since=os.clock()
  end
end

return Net
