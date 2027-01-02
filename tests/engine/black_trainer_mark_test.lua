-- Black and White: a trainer who sees the player shows the mark first
-- (issue 3283).
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness").suite("Black trainer mark")
local Movement = require("src.core.game5.field.Movement")
local C = {}
require("src.core.game5.script.Trainers").install(C)

local function sighted(movement)
  local trainer = {id=3,kind="actor",model=1,texture=1,x=10,y=10,dir="right",movement=movement}
  local player = {map="zone:400",x=14,y=10,dir="up"}
  local field = {actors=function() return {trainer} end}
  local s = {g={field=field,player=player},zone={actors={[3]=trainer}},moves={},
    object={id=3,script=3005,dir="right",distance=4,trainer=1},word=function() return 0 end}
  C[0x80](s)
  return Movement.new(field,player,{script={},commands=s.moves}),player
end

local pose,player = sighted(0)
local actor = pose:find(3)
pose:update(player,1/30)
T.eq(actor.icon,50,"the exclamation mark comes up at once")
T.eq(pose.markSound,0x678,"with its sound")
T.eq(actor.x,10,"before the trainer walks")
T.eq(pose.player.dir,"up","and before the player turns")
local walking,ticks = nil,1
while not pose:update(player,1/30) do
  ticks = ticks+1
  if not walking and actor.x~=10 then walking = ticks end
  assert(ticks<400)
end
T.eq(walking,68,"37 ticks of the mark and 30 of rest")
T.eq(actor.x,13,"stops next to the player")
T.eq(player.dir,"left","who turns to the trainer")

pose,player = sighted(53)
pose:update(player,1/30)
T.eq(pose:find(3).icon,nil,"a trainer in hiding shows no mark")

-- A rarer kind of trainer can start the same event.
local wrote
C[0x83]({object={id=1,script=3001,trainer=5},zone={id=9,actors={}},word=function() end,
  write=function(_,_,value) wrote = value end})
T.eq(wrote,0,"every kind of trainer can see the player")
T.finish()
