-- What held buttons open from the title screen: the microphone test (erasing
-- the save: delete_save_test.lua). Needs HEARTGOLD_ROM or SOULSILVER_ROM.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." title services")
local cart=Johto.open()
if not cart then return T.finish() end
local Screens=require("tests.gen4.support.screens")
love=Screens.love()
local Input=require("src.core.Input")
Input:init(true)
local Title=require("src.core.game4.Title")
local MicTest=require("src.core.game4.title.MicTest")
local Chatot=require("src.core.game4.Chatot")
local check,eq=T.check,T.eq
local font=require("src.core.game4.Font").new(cart)

local function start()
  local game={cart=cart,version=cart.version,font=font,time=0,sounds={},played={},screen=function() end}
  game.audio={effect=function(_,id) game.sounds[#game.sounds+1]=id;return true end,
    stopMusic=function() game.silent=true end,play=function(_,id) game.played[#game.played+1]=id end,
    cry=function(_,species,pattern,level) game.cry={species,pattern,level} end,titleFade=function() end}
  game.title=setmetatable({mode="title",since=0},Title)
  return game
end
local function run(game,frames)
  for _=1,frames or 1 do
    game.time=game.time+1/30
    game.title:update(game,1/30)
    if game.pc then game.pc:update(1/30) end
    if game.pc then game.pc:draw() end
  end
end
local function hold(game,...)
  for _,key in ipairs({...}) do Input:keypressed(key) end
  run(game,18)
  for _,key in ipairs({...}) do Input:keyreleased(key) end
end

-- ------- the microphone
do
  local quiet=true
  Chatot.recorder=function()
    return {rate=8056,samples={},poll=function(self)
      for _=1,134 do self.samples[#self.samples+1]=quiet and 0 or 0.3 end
      self.heard=true
      return true
    end,finish=function(self) self.done=true end}
  end
  eq(MicTest.level(140)..MicTest.level(141)..MicTest.level(153)..MicTest.level(167)..MicTest.level(188),"01234","five levels")
  local game=start()
  run(game,62)
  hold(game,"down","tab")
  check(getmetatable(game.pc)==MicTest,"Down and Select")
  run(game,30)
  check(game.pc.loud==0 and not next(game.pc.notes),"silence")
  quiet=false
  run(game,10)
  eq(game.pc.loud,2,"a voice of a third moves the loudspeakers")
  check(game.pc.notes[1] and game.pc.singing,"and lets a note rise")
  local y=game.pc.notes[1].y
  run(game,60)
  check(not game.pc.notes[1] or game.pc.notes[1].y~=y,"up and away")
  check(game.pc.notes[2],"with others after it")
  quiet=true
  run(game,150)
  eq(game.pc.loud,0,"it calms down")
  check(#game.pc.recorder.samples<600,"what was said is thrown away")
  local recorder=game.pc.recorder
  game.pc:pointer(216,176)
  run(game,40)
  check(not game.pc and recorder.done and game.title.mode=="title","Return goes back to the title")
  eq(game.played[1],"title","with its music")
end

-- ------- the cry
do
  local game=start()
  run(game,62)
  game.title:action(game,"z")
  T.same(game.cry,{cart.version=="soulsilver" and 249 or 250,nil,48},"the mascot cries softly")
end
T.finish()
