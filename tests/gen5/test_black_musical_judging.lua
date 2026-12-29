-- Prepared solo shows with supplied records and controlled random draws.
-- No Desk, player profile, save or audio service is involved.
local T=require("tests.harness")
local Judging=require("src.core.game5.activities.MusicalJudging")
local Outfit=require("src.core.game5.activities.Outfit")
local version=(...)=="white" and "white" or "black"
local env=version:upper().."_ROM"
local path=os.getenv(env)
if not path then print("Musical judging skipped (set "..env..")") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"),version)
file:close()
local props=cart:member("a/0/4/5",101)
local outfit=assert(Outfit.new(cart,{id=495}))
assert(Outfit.equip(outfit,28) and Outfit.equip(outfit,63))

-- Pick the first three eligible NPCs, allocate the extra budget to
-- style zero, and suppress random reactions unless testing them.
local function roll(n) return n==100 and 99 or 0 end
local function stage(n,total,random)
  local show=cart:archive("a/1/1/"..n)
  return assert(Judging.new(show.member(0),show.member(2),props,outfit,total,random or roll))
end
local function before(s,tick)
  while s.tick<tick do assert(s:step()) end
end
local function finish(s)
  while not s:complete() do assert(s:step()) end
  return assert(s:finish())
end

local a=cart:archive("a/1/1/1")
T.eq(Judging.new(a.member(0),a.member(2),props,outfit,nil,roll),nil,"no inferred points")
T.eq(Judging.new(a.member(0):sub(2),a.member(2),props,outfit,0,roll),nil,"damaged roster")
T.eq(Judging.new(a.member(0),cart:member("a/1/1/2",2),props,outfit,0,roll),nil,"mixed show data")

local s=stage(1,0)
local me=s.actors[s.player]
T.eq(s.player,2,"shuffled local performer")
T.same(s.values,{[0]=33,10,13,13},"budgets 100/20/40/40 across 3/2/3/3 Props")
T.same(me.points,{[0]=0,10,13,0},"local outfit contribution")
T.check(not s:finish(),"cannot commit an incomplete show")
local open=s.timeline.openTick
before(s,open)
T.check(not s:step(7) and not me.props[7].spent,"open cue follows input")
local calls={}
local function used(actor,slot,p)
  assert(p.spent)
  calls[#calls+1]={actor,slot,p.id}
end
T.check(s:step(7,used) and me.busy==179,"first hand starts on this tick")
T.check(not s:step(8,used) and not me.props[8].spent,"busy hand refused")
before(s,open+180)
T.check(not me.props[7].credited and s.window.left==1,"one update left")
assert(s:step())
T.check(me.props[7].credited and me.busy==0,"180th tick awards credit")
T.check(not s:step(7,used),"spent hand cannot earn twice")
T.check(s:step(8,used) and me.busy==191,"kind zero lasts 192 ticks")
T.same(calls,{{2,7,28},{2,8,63}},"only successful effects call the host")
local result=finish(s)
T.same(result.scores,{[0]=59,59,46,69},"base plus credited hands")
T.same(result.order,{3,0,1,2},"descending score, stable equal scores")
T.eq(result.styles[2],2,"review uses outfit style")
T.check(result.total==46 and s.total==0 and not s:finish(),"single result and no durable mutation")

-- Row 0 has a 1050 update delay, reduced by 60 by the supplied draw.
local npcTick=open+990
s=stage(1,0)
before(s,npcTick)
assert(s:step(7))
local other=s.actors[3].props[7]
T.check(other.spent and s.actors[2].props[7].spent,"simultaneous use spends both")
before(s,npcTick+180)
T.check(not other.credited and s.actors[2].props[7].credited,"one simultaneous winner")

s=stage(1,0)
before(s,npcTick-179)
assert(s:step(7))
before(s,npcTick)
T.eq(s.window.left,1,"last tick before competing request")
assert(s:step())
T.check(not s.window.eligible and s.window.left==179,"overlap restarts without credit")
before(s,npcTick+180)
T.check(not s.window and not s.actors[2].props[7].credited and not s.actors[3].props[7].credited,
  "overlap cancels both bonuses")
s:cancel()
T.check(not s:step() and not s:finish(),"cancel prevents late completion")

s=stage(1,0,function() return 0 end)
before(s,open+1)
assert(s:step(8))
T.eq(s.actors[0].delay,60,"reactive NPC delay")
before(s,open+62)
T.check(s.actors[0].props[7].spent and not s.window.eligible,"NPC response interrupts credit")
s:cancel()
T.check(not s.window and not s:finish(),"cancel during arbitration")

s=stage(1,65534)
before(s,s.timeline.closeTick)
T.check(s:step(8),"close cue follows last accepted input")
before(s,s.timeline.endTick+2)
T.check(not s:complete() and not s:finish() and s.window.left==4,"stream end still has a pending hand")
assert(s:step(nil,nil,true))
T.check(not s.fade and s.window.left==3,"audio wait updates hands")
for _=1,6 do assert(s:step()) end
T.check(s.actors[2].props[8].credited and not s:complete(),"expiry during fade")
assert(s:step())
T.check(s:complete() and not s:step(),"exactly seven fade updates")
result=s:finish()
T.eq(result.scores[result.player],36,"last hand added once")
T.eq(result.total,65535,"cumulative local points saturate")

-- A rival reacts to the player's last eligible press. Arbitration restarts
-- too late to expire naturally. Neither hand may earn a bonus at teardown.
local react=false
s=stage(1,0,function(n) return react and 0 or roll(n) end)
before(s,s.timeline.closeTick)
react=true
assert(s:step(8))
T.eq(s.actors[0].delay,60,"last hand triggers a delayed response")
before(s,s.timeline.endTick+8)
local rival=s.actors[0].props[7]
T.check(s.fade==1 and s.window.prop==rival and not s.window.eligible and s.window.left>1,
  "overlapping response still pending before the final fade tick")
assert(s:step())
T.check(s:complete() and not s.window and not rival.credited and not s.actors[s.player].props[8].credited,
  "fade releases the unresolved hand without awarding either bonus")
result=s:finish()
T.eq(result.scores[result.player],s.actors[result.player].base,"no late player bonus")
T.eq(result.scores[0],s.actors[0].base,"no late rival bonus")

for n=2,4 do
  s=stage(n,0)
  before(s,s.timeline.closeTick+1)
  T.check(not s:step(7),"show "..n.." rejects a late hand")
  result=finish(s)
  T.eq(result.scores[result.player],s.actors[result.player].base,"unused player hands in show "..n)
end

-- Only the five-candidate pool exposes row 3 to the second draw.
local function promoteFourth()
  local draws=0
  return function(n)
    if n==5 then
      draws=draws+1
      if draws==2 then return 3 end
    end
    return roll(n)
  end
end
T.eq(stage(1,249,promoteFourth()).actors[3].species,504,"below the roster threshold")
T.eq(stage(1,250,promoteFourth()).actors[3].species,501,"new candidate at 250 points")

-- In show 4 the second NPC uses a hand in response to its own cue.
s=stage(4,0)
local cue=s.timeline.events[2]
local npc=s.actors[0]
T.check(cue.mode==1 and cue.performerIndex==0 and npc.timing==0xfffd,"matching solo cue")
before(s,cue.tick)
T.check(not npc.delay and not npc.props[7].spent,"no early solo request")
assert(s:step())
T.eq(npc.delay,30,"solo cue schedules after this tick's hand update")
before(s,cue.tick+30)
T.check(not npc.props[7].spent and npc.delay==1,"last queued update")
assert(s:step())
T.check(npc.props[7].spent and npc.busy>0,"solo request reaches the performer")
s:cancel()
T.finish((version=="white" and "White" or "Black").." Musical judging")
