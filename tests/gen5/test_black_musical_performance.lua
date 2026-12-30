-- Prepared controller checks, using real show data and a silent audio log.
-- The host tests cover keyboard, focus, display and input dispatch.
love=require("tests.love_stub")
local T=require("tests.harness")
local Performance=require("src.core.game5.activities.MusicalPerformance")
local Outfit=require("src.core.game5.activities.Outfit")
local version=(...)=="white" and "white" or "black"
local env=version:upper().."_ROM"
local path=os.getenv(env)
if not path then print("Musical performance skipped (set "..env..")") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"),version)
file:close()
local g={cart=cart,track=1047,battle=require("src.core.game5.Battle").new(cart),audio={}}
local mon=g.battle:mon(495,15)
mon.nickname="Leaf"
local outfit=assert(Outfit.new(cart,mon))
assert(Outfit.equip(outfit,28) and Outfit.equip(outfit,63))
local state={shows={[1]=1}}
local tracks,playing={},{}
function g:music(id)
  tracks[#tracks+1]=id or false
  self.track=id
end
function g.audio:effect(id) playing[id]=true return true end
function g.audio:stopEffect(id) playing[id]=nil end
function g.audio:effectPlaying() return false end
local function perform(title)
  local stage,err=Performance.new(g,state,1,title,mon,outfit)
  if not stage then return nil,err end
  local result,why=Performance.play(g,state,stage)
  return result,result and stage or why
end
local function play()
  tracks={}
  return perform("Stardom")
end

-- A bad show must never enter the host or consume a previous result.
local started=false
function g:playMusical() started=true end
for _,bad in ipairs({"missing","damaged"}) do
  g.cart={archive=function(_,name)
    if name~="a/1/1/1" then return cart:archive(name) end
    if bad=="missing" then error("missing archive") end
    return {member=function(i) return i==0 and cart:member(name,0) or "" end}
  end}
  local result,reason=play()
  T.check(not result and reason=="Missing or damaged Musical data. Please re-import Black.",
    bad.." show refused")
  T.check(not started and not next(tracks),"no stage or music on "..bad.." show")
end
g.cart=cart
local function advance(stage,tick)
  while stage.tick<tick do
    assert(Performance.update(g,1/60,{})==false)
  end
end
function g:playMusical(controller,stage)
  self.musical=stage
  local tl=stage.timeline
  local player=stage.actors[stage.player]
  T.check(stage.mon==mon and stage.names[stage.player]=="Leaf" and player.species==mon.id,
    "chosen performer")
  T.check(player.props[7].id==28 and player.props[8].id==63,"selected outfit")
  advance(stage,tl.openTick)
  T.same(tracks,{1109,false},"intro and stop, no extra music")
  T.eq(controller.update(self,2/60,{left=true}),false,"catch up across opening")
  T.check(stage.tick==tl.openTick+2 and not player.props[7].spent and self.track==1110,
    "opening press does not repeat on the first eligible tick")
  self.paused=true
  controller.update(self,1/60,{right=true})
  self.paused=false
  T.check(stage.tick==tl.openTick+2 and not player.props[8].spent,"pause freezes stage")
  controller.update(self,1/60,{}, {x=32,y=160})
  controller.update(self,1/60,{right=true})
  T.check(stage.appeals==1 and not player.props[8].spent and next(playing),"busy refuses second hand")
  local done,reason=controller.update(self,1/60,{b=true})
  controller.release(self)
  self.musical=nil
  return done,reason
end
local result,reason=play()
T.check(result==nil and reason==nil and not next(playing),"cancel stops active effects")
T.same(tracks,{1109,false,1110,1047},"B restores previous track exactly once")

for _,failure in ipairs({"error","premature","exception"}) do
  function g:playMusical(controller,stage)
    self.musical=stage
    advance(stage,235)
    self.musical=nil
    if failure=="exception" then error("interrupted") end
    if failure=="error" then stage.error="render failed" end
    return true
  end
  T.check(not play() and g.track==1047,"restore on "..failure)
end
T.same(state,{shows={[1]=1}},"no record change on any failure")

function g:playMusical(controller,stage)
  self.musical=stage
  -- Overlay 132 +0x1658: no other performer answers the last press.
  stage.roll=function(n) return n-1 end
  local tl=stage.timeline
  advance(stage,tl.closeTick)
  controller.update(self,1/60,{right=true})
  T.check(stage.appeals==1 and self.track==nil,"last press accepted before stop")
  advance(stage,tl.endTick+2)
  T.check(stage.window and not stage:complete() and not state.musicalPoints,
    "stream end has a pending hand and no award")
  for _=1,7 do controller.update(self,1/60,{}) end
  T.check(stage:complete() and not stage.window and not state.musicalPoints,
    "resolution precedes return to the desk")
  self.musical=nil
  return stage:complete()
end
local completed,stage=play()
T.check(completed and completed.total==state.musicalPoints and #completed.order==4,
  "four results and one cumulative award")
T.check(completed and stage.closed and not stage:finish(),"cannot award again")
T.same(tracks,{1109,false,1110,false,1047},"stop at closing and restore on completion")
T.finish((version=="white" and "White" or "Black").." Musical performance")
