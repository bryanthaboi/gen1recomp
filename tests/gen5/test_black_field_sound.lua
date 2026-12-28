local T = require("tests.harness").suite("Black field audio")
local Story = require("src.core.game5.Story")
local Scenes = require("src.core.game5.Scenes")
local Opening = require("src.core.game5.Opening")

local cues = {}
local g = {audio={},field={},player={map="bedroom",stage=0}}
function g.audio:effect(id) cues[#cues+1]=id end
function g.audio:fanfarePlaying() return self.active end
function g:place(target) self.player.map=target.map end
function g:resume() self.resumed=true end

T.eq(Opening.music(1),nil,"publisher card has no music")
T.eq(Opening.music(8),1173,"coronation music")
T.eq(Opening.music(22),1003,"opening music")
T.eq(Opening.music(70),1004,"last movie cue")
g.waitingForBianca=true
T.eq(Story.fieldMusic(g),1018,"town music before Bianca")
g.waitingForBianca=nil
T.eq(Story.fieldMusic(g),1161,"friends theme survives the gift and battles")
g.player.stage=1
T.eq(Story.fieldMusic(g),1018,"town music resumes after Cheren")
g.player.stage=5
g.player.map="town"
local function door(map)
  local pose={time=0}
  g.time=0
  local co=coroutine.create(Story.warp)
  function g.field:pose() return pose end
  function g.field:animate(_,name,dt)
    if name=="exitDoor" then pose.doorTime,pose.doorClose=-16,8 end
    pose.time=pose.time+60*dt
    return pose.time>=24
  end
  local resume=g.resume
  function g:resume(...) assert(coroutine.resume(co,...)) end
  g:resume(g,{map=map})
  for _=1,36 do
    if coroutine.status(co)=="dead" then break end
    g.time=g.time+1/60
    Scenes.update(g,1/60)
  end
  T.eq(coroutine.status(co),"dead","door and room fade finish")
  g.resume=resume
end
door("home")
T.eq(cues[1],1669,"house door opens")
door("town")
T.eq(cues[2],1670,"house door closes")
Story.warp(g,{map="route"})
Story.talk(g,"floor",0,0)
T.eq(#cues,2,"no door or chime on the route boundary or empty ground")
g.text={get=function() return "Sign" end}
function g:say() end
Story.talk(g,"sign",790,710)
T.eq(cues[3],1351,"sign interaction chimes")

local pose={time=0,doorTime=12,doorClose=36}
function g.field:pose() return pose end
function g.field:animate(_,_,dt) pose.time=pose.time+60*dt end
g.mode="walkscene"
for _=1,8 do Scenes.update(g,0.1) end
T.eq(cues[4],1669,"lab entrance")
T.eq(cues[5],1670,"lab door shuts")
T.eq(#cues,5,"each door cue plays once")
pose.time=0
Scenes.update(g,0,true)
T.eq(#cues,5,"skipping the animation does not stack sounds")

Scenes.waitFanfare(g)
T.eq(g.mode,"walkscene","a muted fanfare never delays a script")
g.audio.active=true
local wait=coroutine.create(Scenes.waitFanfare)
assert(coroutine.resume(wait,g))
T.eq(g.mode,"fanfare","a playing fanfare suspends the script")
Scenes.update(g,0.1)
T.check(not g.resumed,"script still waiting")
g.audio.active=false
Scenes.update(g,0.1)
T.check(g.resumed,"script resumes when the cue finishes")

local path=os.getenv("BLACK_ROM")
if path then
  local f=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(f:read("*a"))
  f:close()
  local zones=require("src.import.gen5.Binary").reader(cart:member("a/0/1/2",0))
  for map,id in pairs({town=389,home=390,bedroom=391,bianca=392,lab=396,route=317}) do
    g.player.map=map
    for season=0,3 do
      T.eq(Story.fieldMusic(g),zones.u16(id*48+12+season*2),map.." seasonal score")
    end
  end
end
T.finish()
