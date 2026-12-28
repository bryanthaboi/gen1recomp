-- luajit tests/gen4/ball_test.lua
-- Poké Ball paths by 30 Hz tick, against battle_anim_ball.c and frames of the
-- original game recorded in melonDS.
local T=require("tests.harness").suite("HeartGold Poké Ball throws")
local Ball=require("src.core.game4.battle.Ball")
local function at(p) return p and {p.x,p.y,p.cell} end

-- An opponent's Ball lies on the ground, turns white and is never in the air.
local foe={toX=192,toY=86,gone=60}
Ball.start(foe,nil)
for t=0,21 do T.same(at(Ball.send(foe,false,t)),{192,86,0},"closed on the ground") end
T.eq(Ball.send(foe,false,21).fade,0,"no flash before it opens")
T.eq(Ball.send(foe,false,29).fade,14,"white")
T.eq(Ball.send(foe,false,24).cell,8,"squashed two ticks after it opens")
T.eq(Ball.send(foe,false,60),nil,"taken away")

-- The player winds up, lets go on tick 15 and the Ball lands by their feet.
local ally={toX=64,toY=144,gone=90}
Ball.start(ally,true)
T.eq(Ball.send(ally,true,3),nil,"still out of sight")
T.same(at(Ball.send(ally,true,4)),{10,116,0},"in the hand")
T.same(at(Ball.send(ally,true,15)),{39,100,0},"let go")
local top=Ball.send(ally,true,26)
T.same({top.x,top.y},{51,74},"48 pixels above the line at the middle")
for t=26,30 do local p=Ball.send(ally,true,t) T.same({p.x,p.y},{51,74},"turning in the air") end
T.check(Ball.send(ally,true,27).rotation~=Ball.send(ally,true,28).rotation,"it spins while it hangs")
local low=Ball.send(ally,true,41)
T.same({low.x,low.y,low.rotation},{64,144,0},"on the ground and upright")
T.eq(Ball.send(ally,true,45).fade,14,"white when it opens")
local later={toX=64,toY=144,gone=90}
Ball.start(later,nil)
T.same({Ball.send(later,true,0).x,Ball.send(later,true,0).y},{10,100},"later throws come from the left")

T.same({Ball.target(true)},{64,144},"single partner")
T.same({Ball.target(false,2)},{176,80},"second opponent")
local Particles=require("src.core.game4.battle.Particles")
do
  local spark={resist=1,pull={x=0,y=0,mag=.1}}
  local far=0
  for t=1,30 do far=math.max(far,(Particles.swirl(spark,0,0,1,0,t))) end
  T.check(far<30 and (Particles.swirl(spark,0,0,1,0,30))<far,"sparks are drawn back in")
  local x,y=Particles.swirl({resist=1,turn=math.pi/2},1,0,0,0,1)
  T.check(math.abs(x)<1e-6 and math.abs(y+1)<1e-6,"sparks turn anticlockwise")
end
T.same({Ball.light(true)},{59,153},"light from the partner's Ball")
T.same({Ball.light(false)},{193,89},"light from the opponent's Ball")
T.check(Ball.allyGone<Ball.allyOpen,"a partner's Ball is gone before the Pokémon grows")
local back={toX=64,toY=152,closed=33}
T.same(at(Ball.recall(back,3)),{64,152,8},"closed at the feet")
T.eq(Ball.recall(back,4).cell,9,"open to take the Pokémon back")
T.eq(Ball.recall(back,17).cell,8,"closed while it shrinks")
T.eq(Ball.recall(back,33),nil,"put away")
T.same({Ball.color(4),Ball.color(3),Ball.color(99)},{0x7adf,0x7af0,0x7adf},"Ball colors")

-- A catch: up from the lower left, open, closed again, down, bounce, shake.
local a={land=19,opened=39,absorb=42,shakes=1}
Ball.capture(a,70)
a.result=a.bounce+24+34
T.same({Ball.catch(a,0).x,Ball.catch(a,0).y},{-30,160},"from the lower left")
T.same({Ball.catch(a,17).x,Ball.catch(a,17).y},{192,56},"at the target")
T.check(Ball.catch(a,9).y<56,"in an arc")
T.eq(Ball.catch(a,42).cell,9,"open while the Pokémon goes in")
T.eq(Ball.catch(a,a.flash).cell,0,"closed")
T.eq(Ball.catch(a,a.flash+4).fade,0,"a moment before the flash")
T.eq(Ball.catch(a,a.flash+9).fade,12,"gold flash")
T.same({Ball.catch(a,a.drop-1).y,Ball.catch(a,a.drop).y},{56,59},"still, then falling")
T.eq(a.drop-a.flash,17,"the drop waits for the flash")
T.eq(Ball.catch(a,a.bounce-1).y,88,"dropped 32 pixels")
T.eq(Ball.catch(a,a.bounce+3).y,71,"first bounce")
T.eq(Ball.catch(a,a.shake).x,190,"first shake")
T.eq(Ball.catch(a,a.result+1).cell,9,"breaks open")
T.eq(Ball.catch(a,a.result+5),nil,"gone after a breakout")
T.finish()
