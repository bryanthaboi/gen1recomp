-- The evolution scene, ov195 0x022040e0. It runs in the current event, from
-- a black screen to a black screen. The lower screen stays black.
local Progression = require("src.core.game5.Progression")
local Scenes = require("src.core.game5.Scenes")
local EvolutionView = require("src.core.game5.EvolutionView")
local Evolution = {}
Evolution.__index = Evolution
local floor = math.floor
local start,show,congratulations,learned = 0x3f2,0x3f3,0x519,0x515
local swing = {[0x212]=0x7de,[0x212+0x37]=0x7de,[0x212+0x6e]=0x7de,[0x212+0xa5]=0x7de,[0x212+0xd2]=0x7e0}
-- Frames. The first song loads during lead and lasts until second.
local loading,opened,lead,second,shatter = 45,131,38,96,0x5a

local function pages(g,bank,id,...)
  local slots,out={...},{}
  local line=g.text:get(bank,id):gsub("{be01:0}\n?","\f"):gsub("{be%x%x:%d+}","")
  line=line:gsub("{%x+:(%d+)}",function(n) return tostring(assert(slots[tonumber(n)+1])) end)
  for page in line:gmatch("[^\f]+") do out[#out+1]=page end
  return out
end

function Evolution.say(g,bank,id,...) g:say(table.concat(pages(g,bank,id,...),"\f")) end
function Evolution.ask(g,bank,id,...)
  local list=pages(g,bank,id,...)
  local question=table.remove(list)
  if #list>0 then g:say(table.concat(list,"\f")) end
  return g:ask(question)
end
local say,ask=Evolution.say,Evolution.ask

-- Asks for a move to forget when all four places are full.
local scene={bank=204,learned=3,full=4,forgot=5,after=6,give=7,kept=8}
local bag={bank=157,learned=41,full=32,forgot=40,after=41,give=35,kept=38}
local function teach(g,mon,id,words)
  local data,name=g.battle.data,g.battle:label(mon)
  local move,bank=data:move(id).name,words.bank
  if #mon.moves<4 then
    Progression.learn(data,mon,id)
    g.audio:fanfare(learned)
    return say(g,bank,words.learned,name,move)
  end
  while true do
    if ask(g,bank,words.full,name,move) then
      local slot=require("src.core.game5.menu.Summary").pick(g,mon,id)
      local old=slot and mon.moves[slot]
      if old and Progression.learn(data,mon,id,slot) then
        say(g,bank,words.forgot,name,data:move(old.id).name)
        g.audio:fanfare(learned)
        return say(g,bank,words.after,name,move)
      end
    end
    if ask(g,bank,words.give,name,move) then return say(g,bank,words.kept,name,move) end
  end
end

-- The moves of the present level, in the scene or in the Bag.
function Evolution.moves(g,mon,words)
  for _,row in ipairs(g.battle.data:personal(mon.id,mon.form).learn) do
    local known=row.level~=mon.level
    for _,move in ipairs(mon.moves) do known=known or move.id==row.id end
    if not known then teach(g,mon,row.id,words or bag) end
  end
end

function Evolution:advance()
  local due=floor((self.g.time-self.started)*60+1e-6)
  while self.ticks<due do
    self.ticks=self.ticks+1
    if self.ticks>loading then self.view:step() end
  end
end

local function frame(self)
  Scenes.timed(self.g,"evolution",1/60)
  self:advance()
end
local function wait(self,ticks) for _=1,ticks do frame(self) end end

local function cry(self,mon)
  self.g.audio:cry(mon.id)
  for _=1,300 do
    frame(self)
    if not self.g.audio:cryPlaying() then return end
  end
end

-- State 8. The sounds count their own frames, which stop during the light.
local function change(self,stoppable)
  local g,view=self.g,self.view
  local count,tick,running,broken,peak,back=0,0,true,false,false,false
  view:start()
  g.audio:effect(0x7dc)
  self.stop=nil
  while not view:done() do
    frame(self)
    if tick==second then g:music(show) end
    if view.peak and not peak then
      g.audio:hold(true)
      g.audio:effect(0x7df)
      peak,running=true,false
    end
    if view.dimmed and not back then back,running=true,not view.cancelled end
    if running then
      if not broken and count>=shatter and tick>second then
        g.audio:effect(0x7dd)
        broken=true
      elseif swing[count] then g.audio:effect(swing[count]) end
      count=count+1
    end
    if self.stop and stoppable and tick>second then view:cancel() end
    self.stop,tick=nil,tick+1
  end
  return not view.cancelled
end

local function look(data,mon,id)
  local out={}
  for k,v in pairs(mon) do out[k]=v end
  out.id=id
  if out.form and out.form>=(data:personal(id).forms or 1) then out.form=nil end
  return out
end

-- found comes from Progression.target. Returns whether the Pokémon evolved.
function Evolution.run(g,mon,found)
  local data,name=g.battle.data,g.battle:label(mon)
  local speaker=g.speaker
  local view=EvolutionView.new(g.cart)
  view.old,view.new=look(data,mon,mon.id),look(data,mon,found.id)
  local self=setmetatable({g=g,view=view,started=g.time,ticks=0},Evolution)
  g.evolution,g.speaker=self,nil
  g:music(nil)
  wait(self,loading+opened)
  say(g,172,0,name)
  cry(self,view.old)
  g:music(start)
  wait(self,lead)
  local done=change(self,found.trigger=="level")
  cry(self,done and view.new or view.old)
  if done then
    Progression.transform(data,g.player,mon,found)
    g.audio:fanfare(congratulations)
    say(g,172,2,name,data:personal(mon.id).name)
    g.audio:hold(false)
    g.audio:fadeMusic(127,3,true)
    Evolution.moves(g,mon,scene)
  else
    g:music(nil)
    say(g,172,1,name)
  end
  g.audio:fadeMusic(0,30)
  Scenes.cover(g,"evolution",20)
  g.evolution,g.speaker=nil,speaker
  view:release()
  return done
end

function Evolution.after(g)
  local battle=g.battle
  for _,mon in ipairs(g.player.party) do
    local found=battle.leveled and battle.leveled[mon] and mon.hp>0
      and Progression.target(battle.data,g.player,mon,{level=true})
    if found then Evolution.run(g,mon,found) end
  end
end

function Evolution:press(key) if key=="b" then self.stop=true end end

-- parts holds the message window and the choice of the field.
function Evolution.draw(g,index,parts)
  local self=g.evolution
  if index==2 or self.ticks<=loading then return end
  local battle=g.battle
  battle.view=battle.view or require("src.core.game5.battle.View").new(g.cart,battle)
  self:advance()
  self.view:draw(battle.view.art)
  if g.mode=="dialogue" then parts.message(g,g.page,floor(g.printTime*g.printRate))
  elseif g.mode=="confirm" then parts.confirmation(g) end
end

return Evolution
