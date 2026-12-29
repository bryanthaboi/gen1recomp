package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local DSInput=require("src.mods.DSInput")
local Version=require("src.core.GameVersion")
local previous=Version.get()
T.sdk.captureRuntime()
Version.set("black")
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Input","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.seen,out.eat={}, {}
  for _,name in ipairs({"input.key","input.gamepad","input.pointer","input.wheel"}) do
    mod.hooks:wrap(name,function(nextLink,game,ev)
      out.seen[#out.seen+1]=ev
      if out.eat[name] then return true end
      return nextLink(game,ev)
    end)
  end
  mod.hooks:wrap("music.select",function(nextLink,song,ctx) out.ctx=ctx return out.song or nextLink(song,ctx) end)
  mod.hooks:wrap("music.volume",function(nextLink,volume,ctx) return nextLink(volume,ctx)*0.5 end)
  for _,name in ipairs({"music.started","music.stopped","sound.played"}) do
    mod.events:on(name,function(ev) out[name]=ev end)
  end
]])
local class={}
class.__index=class
for _,name in ipairs({"keypressed","keyreleased","gamepadpressed","gamepadreleased","gamepadaxis","wheelmoved",
    "touchmoved","touchreleased"}) do
  class[name]=function(self,...) self.log[#self.log+1]={name,...} end
end
function class:pointer(x,y) self.log[#self.log+1]={"pointer",x,y} end
function class:touchpressed(_,x,y) if x<0 then return end self:pointer(x,y) end
function class:mousepressed(x,y,button,istouch) if button==1 and not istouch then self:pointer(x,y) end end
DSInput.install(class)
local banks={[70]={[495]="Snivy"}}
local game=setmetatable({log={},player={map="bedroom"},text={get=function(_,bank,id) return banks[bank][id] or "" end}},class)
game:keypressed("z")
T.eq(#game.log,1,"keys work without mods")
DSHost.start(game,"black")
local probe=assert(game.mods.exports.probe)
local seen=probe.seen

game:keypressed("x")
T.eq(seen[#seen].phase..seen[#seen].key,"pressedx","input.key pressed")
probe.eat["input.key"]=true
local before=#game.log
game:keyreleased("x")
T.check(seen[#seen].phase=="released" and #game.log==before,"a wrapper can eat a key")
game:gamepadaxis("pad","leftx",0.7)
T.check(seen[#seen].phase=="axis" and seen[#seen].value==0.7,"input.gamepad axis")
probe.eat["input.wheel"]=true
game:wheelmoved(0,-1)
T.check(seen[#seen]==-1 and #game.log==before+1,"input.wheel is consumed")

game:mousepressed(140,90,1)
local ev=seen[#seen]
T.check(ev.phase=="pressed" and ev.source=="mouse" and ev.gameX==140 and ev.gameY==90 and ev.insideGame,"input.pointer in the viewport")
T.same(game.log[#game.log],{"pointer",140,90},"the stylus still lands")
game:mousemoved(150,90,10,0)
T.check(seen[#seen].phase=="moved" and seen[#seen].dx==10,"input.pointer moved")
game:mousereleased(150,90,1)
T.eq(seen[#seen].phase,"released","input.pointer released")
probe.eat["input.pointer"]=true
before=#game.log
game:touchpressed(7,300,300)
T.check(seen[#seen].source=="touch" and #game.log==before,"a consumed touch never lands")
local count=#seen
game:touchpressed(8,-5,0)
T.eq(#seen,count,"a touch on the pad is not a pointer event")

local Audio=require("src.mods.DSAudio")
local audio={id=1100,musicGain=1}
game.audio=audio
T.eq(Audio.select(audio,1101,"direct"),1101,"music.select keeps the song")
T.eq(probe.ctx.reason,"direct","and says why")
probe.song=1200
T.eq(Audio.select(audio,1101),1200,"music.select changes the song")
T.eq(Audio.volume(audio,0.8),0.4,"music.volume scales")
Audio.started(audio,1200,1100)
T.check(probe["music.started"].song==1200 and probe["music.started"].previous==1100,"music.started")
Audio.stopped(audio,1200)
T.eq(probe["music.stopped"].song,1200,"music.stopped")
Audio.played(audio,"cry",nil,495)
T.check(probe["sound.played"].kind=="cry" and probe["sound.played"].name=="SNIVY","sound.played names the cry")
T.eq(Audio.select({id=1},1101),1101,"another player's music is left alone")
DSHost.close(game)
T.eq(Audio.volume(audio,0.8),0.8,"nothing after the session")
require("src.mods.Loader").endSession()
T.sdk.restoreRuntime()
Version.set(previous)
T.finish("ds_input_audio")
