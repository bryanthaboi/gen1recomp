-- The Hall of Fame: the teams that have beaten the League, and what follows
-- such a win (game_clear.c). The party is registered, the game is saved, the
-- credits run and the game starts over. A win over Red skips the first part.
local Art = require("src.core.game4.UiArt")
local Credits = require("src.core.game4.Credits")
local Fade = require("src.core.game4.hall.Fade")
local Input = require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Party = require("src.core.game4.hall.Party")
local Profile = require("src.core.game4.Profile")
local Records = require("src.core.game4.Records")
local Register = require("src.core.game4.hall.Register")
local Roster = require("src.core.game4.battle.Roster")
local Rope = require("src.core.game4.field.Rope")
local Actors = require("src.core.game4.Actors")
-- realtime keeps the scenes at their own speed, in step with the music.
local HallOfFame = {realtime=true}
HallOfFame.__index = HallOfFame

local MOST, LAST = 30, 9999 -- teams that are kept, and the last number
local CLEAR, WAKE = "2404", "2406" -- FLAG_GAME_CLEAR; Continue starts in the bedroom
local WINS = 74 -- GAME_STAT_LEAGUE_WINS
local save = 1562
local room = {map=64,warp=65535,x=6,z=6,dir="down"}
local yield, floor = coroutine.yield, math.floor

-- ------- the teams

-- first empties the list, as for a player who hadn't won before.
function HallOfFame.add(p,first)
  if first then p.hallOfFame = {total=0,teams={}} end
  p.debut = p.debut or os.date("%Y-%m-%d %H:%M") -- for the Trainer Card
  local hall = Profile.get(p,"hallOfFame")
  if hall.total >= LAST then return end
  local mons = {}
  for _,record in ipairs(Register.party(p)) do
    local moves = {}
    for i=1,math.min(4,#record.moves) do moves[i] = record.moves[i] end
    local nick = record.nickname
    mons[#mons+1] = {species=record.species,level=record.level,form=record.form or 0,pid=record.pid,
      otId=record.otId or p.trainerId%65536,otSecret=record.otSecret or not record.otId and p.secretId or nil,nickname=nick ~= "" and nick or nil,ot=record.ot or p.name,moves=moves}
  end
  hall.total = hall.total+1
  if #hall.teams >= MOST then table.remove(hall.teams,1) end
  hall.teams[#hall.teams+1] = {mons=mons,date=os.date("%Y-%m-%d")}
end

function HallOfFame.count(p)
  return p.hallOfFame and p.hallOfFame.total or 0
end

-- Continue after the credits: the player wakes up in the bedroom, whose
-- people stand where they would after coming in by a door.
function HallOfFame.wake(p)
  if not (p.flags and p.flags[WAKE]) then return end
  p.flags[WAKE] = nil
  local to = p.dynamicWarp or room
  p.map,p.x,p.z,p.y,p.dir = to.map,to.x,to.z,nil,to.dir
  p.actors,p.liftUp,p.travel = nil,nil,nil
end

-- ------- what follows a win

local function frame(n) for _=1,2*(n or 1) do yield() end end

local function fade(self,out)
  self.fade = Fade.new(8,out)
end

local function say(self,id)
  self.text,self.shown = self.game.dialogue:message(40,id,self.game.player.name,true),0
  repeat frame() until self.shown >= #self.text
end

local function write(self)
  local game,p = self.game,self.game.player
  Roster.heal(game.cart,p)
  -- The original keeps the teams apart from the save and writes them after it.
  -- Here they are one file, and both are safe or neither.
  local hall = p.hallOfFame
  local before = hall and {total=hall.total,teams={unpack(hall.teams)}}
  if not self.red then HallOfFame.add(p,not self.cleared) end
  local ok,why = game:write()
  if not ok then
    p.hallOfFame = before
    require("src.core.Logger").warn("HeartGold was not saved after the League: %s",tostring(why))
  end
  return ok
end

local function play(self,scene)
  self.scene = scene
  repeat yield() until scene.done
  self.scene = nil
end

local function flow(self)
  local game = self.game
  if not self.red then
    play(self,Register.new(game))
    play(self,Party.new(game,Register.party(game.player)))
  end
  self.window = true
  fade(self,false)
  repeat frame() until self.fade.done
  self.icon = self.time
  say(self,15)
  local ok = write(self)
  self.icon = nil
  say(self,ok and 16 or 18)
  game:effect(save)
  frame(33)
  fade(self,true)
  local audio = game.audio
  if audio.fadeMusic then audio:fadeMusic(0,127) end
  frame(127)
  if audio.stopMusic then audio:stopMusic() end
  frame(33)
  repeat frame() until self.fade.done
  self.window,self.text = nil,nil
  play(self,Credits.new(game,{girl=game.player.sprite == Actors.female,cleared=self.cleared}))
end

-- CallTask_GameClear. The script that asked for this never goes on.
function HallOfFame.new(game,red)
  local p = game.player
  local self = setmetatable({game=game,red=red,cleared=p.flags[CLEAR] == true,time=0,clock=0,
    thread=coroutine.create(flow)},HallOfFame)
  p.dynamicWarp = {map=room.map,warp=room.warp,x=room.x,z=room.z,dir=room.dir}
  Rope.set(p,60,695,397)
  p.flags[WAKE],p.flags[CLEAR] = true,true
  if not red then Records.add(p,WINS,1) end
  return self
end

function HallOfFame:update(dt)
  -- By now the script waits for this scene, and nothing may be in the way of
  -- the save.
  self.game.events.thread = nil
  self.clock = self.clock+dt*60
  while self.clock > 1-1e-6 do
    self.clock,self.time = self.clock-1,self.time+1
    local scene = self.scene
    -- The credits move 30 times a second, the others 60.
    if scene and (getmetatable(scene) ~= Credits or self.time%2 == 0) then scene:tick() end
    if self.fade and self.time%2 == 0 then self.fade:tick() end
    if self.text and self.shown < #self.text then
      local speed = Input:isDown("b") and 180 or TextSpeed(self.game.player.settings)
      self.shown = math.min(#self.text,self.shown+speed/60)
    end
    local ok,why = coroutine.resume(self.thread,self)
    if not ok then error(debug.traceback(self.thread,why),0) end
    if coroutine.status(self.thread) == "dead" then return self.game:restart() end
  end
end

function HallOfFame:action(key) if self.scene then self.scene:action(key) end end
function HallOfFame:pointer(x,y) if self.scene then self.scene:pointer(x,y) end end

-- ------- drawing

-- WaitingIcon_New: a turning Poké Ball beside the message.
local function waiting(self,g)
  local at = floor((self.time-self.icon)/16)%8
  self.icons = self.icons or {}
  local frameId = self.game.hud.frameId or 0
  self.icons[at] = self.icons[at] or Art.tiles(self.game.cart,"a/0/3/8",23,26+frameId,2,2,{first=at*4})
  g.setColor(1,1,1)
  g.draw(self.icons[at],240,168)
end

function HallOfFame:draw()
  local g,game = love.graphics,self.game
  if self.scene and getmetatable(self.scene) == Credits then return self.scene:draw() end
  if game.dualScreen then
    game:screen(2)
    g.setColor(0,0,0)
    g.rectangle("fill",0,0,256,192)
    game:screen(1)
  end
  if self.scene then return self.scene:draw() end
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  if not self.window then return end
  if self.text then
    local n = floor(self.shown)
    while n > 0 and (self.text:byte(n+1) or 0) >= 128 and self.text:byte(n+1) < 192 do n = n-1 end
    game.hud:message(self.text:sub(1,n))
    if self.icon then waiting(self,g) end
  end
  if self.fade then self.fade:draw(g) end
end

return HallOfFame
