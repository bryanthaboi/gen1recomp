-- An Egg hatches, ov215 0x021f57e0. It runs in the current event, from a
-- black screen to a black screen. The lower screen stays black.
local Breeding = require("src.core.game5.Breeding")
local HatchView = require("src.core.game5.HatchView")
local Scenes = require("src.core.game5.Scenes")
local Hatch = {}
local floor = math.floor
local start,show,congratulations = 0x3f2,0x3f3,0x519
-- Frames. The first song loads after the bands open and lasts until second.
local loading,second = 27,76

local function frame(self)
  Scenes.timed(self.g,"stage",1/60)
  Hatch.advance(self)
end
local function wait(self,ticks) for _=1,ticks do frame(self) end end

function Hatch.advance(self)
  local due=floor((self.g.time-self.started)*60+1e-6)
  while self.ticks<due do
    self.ticks=self.ticks+1
    if self.ticks>loading then self.view:step() end
  end
end

-- 0x021f6828, counted from the first frame of the Egg.
local taps={[0xa]=0x7b0,[0xf]=0x7b0,[0x55]=0x7b0,[0x5a]=0x7b0,[0x14]=0x7a2,[0x6d]=0x7a2,[0xda]=0x5d0}
local function shake(self)
  local g,view=self.g,self.view
  local rattling,rest,part=false,0,0
  for tick=1,view.life do
    if view.strange then
      if tick==10 then g.audio:effect(0x7a3) part=1
      elseif part==1 and tick>10 and not g.audio:effectPlaying(0x7a3) then
        g.audio:effect(0x7a8)
        part=2
      end
    else
      if taps[tick] then g.audio:effect(taps[tick]) end
      if rattling and not g.audio:effectPlaying(0x7af) then
        rattling=false
        rest=tick>=0x96 and tick<0x135 and 0x14 or 0
      end
      if tick>=0x96 and tick<view.life and not rattling then
        if rest==0 then
          g.audio:effect(0x7af)
          rattling=true
        else rest=rest-1 end
      elseif tick==view.life and rattling then g.audio:stopEffect(0x7af) end
    end
    frame(self)
  end
end

function Hatch.run(g,mon)
  local data,p=g.battle.data,g.player
  local speaker,talker=g.speaker,g.talker
  local view=HatchView.new(g.cart,mon.id==490)
  local self={g=g,screen=Hatch,view=view,started=g.time,ticks=0}
  g.stage,g.speaker,g.talker=self,nil,nil
  g:music(nil)
  while not view:opened() do frame(self) end
  g:music(start)
  wait(self,second)
  g:music(show)
  view:start()
  shake(self)
  g.audio:effect(0x78f)
  while not view:lit() do frame(self) end
  g.audio:hold(true)
  Breeding.hatch(data,p,mon,g)
  view:show(mon)
  wait(self,0x78)
  view:reveal()
  wait(self,0x41)
  g.audio:cry(mon.id)
  for _=1,300 do
    frame(self)
    if not g.audio:cryPlaying() then break end
  end
  g.audio:fanfare(congratulations)
  local name=data:personal(mon.id,mon.form).name
  local function line(id) return (g.text:get(260,id,true):gsub("{0101:0}",name):gsub("{.-}","")) end
  g:say(line(1))
  g.audio:hold(false)
  g.audio:fadeMusic(127,6,true)
  local named=g:ask(line(2))
  g.audio:fadeMusic(0,60)
  Scenes.cover(g,"stage",16)
  g.stage,g.speaker,g.talker=nil,speaker,talker
  g.balloon=nil
  view:release()
  if named then mon.nickname=require("src.core.game5.Story").nickname(g,mon) end
end

function Hatch.stage(g,index,parts)
  local self=g.stage
  if index==2 or self.ticks<=loading then return end
  local battle=g.battle
  battle.view=battle.view or require("src.core.game5.battle.View").new(g.cart,battle)
  Hatch.advance(self)
  self.view:draw(battle.view.art)
  if g.mode=="dialogue" then parts.message(g,g.page,floor(g.printTime*g.printRate))
  elseif g.mode=="confirm" then parts.confirmation(g) end
end

return Hatch
