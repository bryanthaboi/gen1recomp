-- Prepared scene fixture. Script 658 owns the Route 5 story transition.
local T = require("tests.harness")
local Drawbridge = require("src.core.game5.field.Drawbridge")
local Scenes = require("src.core.game5.Scenes")
local calls = {}
local g = {
  cart={member=function() return nil end},
  player={season=1,vars={[0x4093]=2}},mode="field",time=12,
  audio={effect=function(_,id) calls[#calls+1]=id end},
}
local function rejected(id,param,reason)
  local ok,err = pcall(Drawbridge.play,g,id,param)
  T.check(not ok and tostring(err):find(reason,1,true),"reject "..reason)
  T.check(g.mode=="field" and not g.drawbridge and not g.duration,"no partial scene")
  T.eq(#calls,0,"no cues for invalid scene")
end
rejected(3,0,"Unexpected drawbridge scene")
rejected(15,1,"Unexpected drawbridge scene")
rejected(15,0,"re-import Black")

local path = os.getenv("BLACK_ROM")
if path then
  local file = assert(io.open(path,"rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  function g.cart:member(archive,id)
    if id==224 then return cart:member(archive,id):sub(1,-2) end
    return cart:member(archive,id)
  end
  rejected(15,0,"Invalid camera track")
  g.cart = cart

  local function mask(season,hour)
    return Drawbridge.load(cart,season,hour).objects[2].visibility:byte(1)%64
  end
  T.eq(mask(2,18),15,"summer daylight")
  T.eq(mask(4,18),41,"winter sunset")
  T.eq(mask(4,19),25,"winter night")

  local done
  local script = coroutine.create(function() done=Drawbridge.play(g,15,0) end)
  function g:resume() assert(coroutine.resume(script)) end
  g:resume()
  local scene = g.drawbridge
  T.check(Scenes.active(g.mode) and g.mode=="drawbridge","scene captures ordinary input")
  T.eq(#scene.objects,3,"both leaves and environment")
  T.eq(Drawbridge.sample(scene,0),0,"initial frame")
  local left,right = scene.objects[1].model.world[1],scene.objects[3].model.world[1]
  T.check(left[2]<-0.85 and right[2]>0.85,"opposing raised leaves")
  T.check(math.abs(scene.camera[0].eye[1]+721.6)<0.2,"opening shot")
  T.eq(Drawbridge.sample(scene,225/30),225,"overhead frame")
  T.check(math.abs(scene.camera[225].eye[2]-100.7)<0.2,"overhead shot")
  T.eq(Drawbridge.sample(scene,451/30),450,"clamped final frame")
  T.check(left[1]==1 and right[1]==1 and left[2]==0 and right[2]==0,"level deck")
  T.check(math.abs(scene.camera[450].eye[3]-313.7)<0.2,"closing shot")

  local function advance(frame)
    g.time = scene.started+frame/30
    Scenes.update(g,1/30,true)
  end
  advance(38)
  T.eq(#calls,0,"skip cannot force the first cue")
  advance(40)
  T.same(calls,{2026},"late update delivers first cue once")
  advance(339)
  T.eq(#calls,1,"no early impact")
  advance(340)
  T.same(calls,{2026,2020},"impact stays synchronized")
  advance(450)
  T.check(not done and g.drawbridge==scene,"final frame holds the script")
  advance(451)
  T.check(done and not g.drawbridge and not g.duration and g.mode=="field","return to script")
  T.eq(g.player.vars[0x4093],2,"scene does not change story progress")
else
  print("Black drawbridge animation checks skipped (set BLACK_ROM)")
end
T.finish("Black drawbridge")
