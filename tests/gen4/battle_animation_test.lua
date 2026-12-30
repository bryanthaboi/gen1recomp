-- Real controller timelines, with a deterministic clock and a silent device.
local T=require("tests.harness").suite("HeartGold battle animation")
local A=require("src.core.game4.battle.Animation")
local Motion=require("src.core.game4.battle.MotionView")
local Battle=require("src.core.game4.battle.Battle")
local Rules=require("src.core.game4.battle.Rules")
local cues,places={},{}
local audio={
  effect=function(_,id,_,_,moves) cues[#cues+1]=id; places[#places+1]=moves or false end,
  stopEffect=function(_,id) cues[#cues+1]=-id end,
  cry=function(_,species,mode,level,side) cues[#cues+1]={species,mode}; places[#places+1]={level,side} end,
  cryPlaying=function(self) return self.hold end,
}
local function count(id)
  local n=0
  for _,cue in ipairs(cues) do if cue==id then n=n+1 end end
  return n
end
local ally={hp=18,maxHp=24,level=10,experience=1040}
local foe={hp=6,maxHp=15,primary=5,secondary=4,volatile={}}
local demo={animated=true,player={settings={1,1}},ally=ally,foe=foe,audio=audio}
A.action(demo,ally,foe,{id=52,type=10},nil,18,15)
local a=demo.anim
T.check(not a.move and not a.shows,"Battle Scene off skips the move script")
T.eq(A.hp(demo,foe),15,"HP starts at the old value")
A.advance(demo,a.flicker/30)
T.eq(Motion.pose(demo,foe),nil,"first damage flicker")
T.same(cues,{1789},"resisted hit without move effects")
T.same(places,{{{at=0,side=117}}},"a foe is hit on the right")
places={}
A.advance({audio=audio,anim={frame=0,length=9,sounds={{at=1,id=1900,pan=-117},{at=3,id=1900,pan=0,kind="pan"},
  {at=4,pan=90,kind="pan"},{at=5,id=1901},{at=6,kind="cry",mon={species=19},pan=-117,volume=90}}}},7/30)
T.same(places,{{{at=0,side=-117},{at=2,side=0},{at=3,side=90}},false,{90,-117}},"sounds move as their script says")
A.advance(demo,3/30)
T.check(Motion.pose(demo,foe),"second flicker restores the picture")
local bar=a.bars[foe]
A.advance(demo,(bar.at+bar.frames/2-a.frame)/30)
T.eq(A.hp(demo,foe),11,"partial HP drain")
A.advance(demo,1)
T.check(not demo.anim and A.hp(demo,foe)==6,"final HP after a long update")
cues={}
A.experience(demo,{experience=1030,level=9,growth={u32=function(offset) return 26*offset end}})
A.advance(demo,6/30)
T.eq(#cues,0,"EXP sound waits for the post-message delay")
A.advance(demo,1/30)
T.same(cues,{1803},"EXP cue starts with the gauge")
A.advance(demo,1)
T.same(cues,{1803,-1803,1804},"EXP sound stops before the level-up cue")
demo.phase,demo.chooseStart,demo.time="choose",1,1+4/30
T.eq(Motion.bob(demo),0,"the prompt precedes the first visible bob")
demo.time=1+5/30
T.same({Motion.bob(demo),Motion.pose(demo,ally).y},{1,-1},"HP box and partner bob in opposite directions")
demo.time=1+14/30
T.same({Motion.bob(demo),Motion.pose(demo,ally).y},{-1,1},"second half of the 18-tick bob")

local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local function roll(n) return n==65536 and 1 or math.max(1,math.floor(n*.4)) end
local function new()
  local p={map=33,x=665,z=404,starter=155,level=10,inventory={["4"]=3},settings={1,0,0}}
  local b=Battle.new(cart,p,74,3)
  b.foe=require("src.core.game4.battle.Rules").mon(cart,74,3)
  b.entryHP=b.foe.hp
  b.random=roll
  b:start({audio=audio,player=p,world={tile=function() return 0x102 end},followerVisible=function() return true end})
  return b
end
local function wait(b,condition)
  for _=1,900 do
    if condition(b) then return end
    b:update(1/60)
  end
  error("stalled in "..b.phase.." / "..tostring(b.anim and b.anim.kind))
end
local function choose(b) return b.phase=="choose" end
local function keys(b,sequence)
  for key in sequence:gmatch("%S+") do b:keypressed(key) end
end
cues={}
local b=new()
keys(b,"z z z")
b:mousepressed(80,40,1)
T.check(b.transition and b.tile==2 and #cues==0,"field capture blocks input")
wait(b,function(q) return q.anim end)
T.eq(Motion.slide(b),272,"opposing bases start offscreen")
keys(b,"z x")
T.eq(b.anim.kind,"entrance","held input cannot skip the opening")
wait(b,function(q) return q.anim and q.anim.kind=="send" end)
T.eq(A.slideX(b.anim,0),-80,"follower walks in from the left")
wait(b,choose)
T.same(cues,{2127,2128,{74},1792,{155}},"both sweeps, one cry per partner, no Ball throw for a follower")
T.same(A.center(b,b.ally),{x=63,y=116},"Cyndaquil follower position after fixed-point interpolation")
T.same(A.center(b,b.foe),{x=192,y=72},"Geodude height and shadow lift")
keys(b,"z z right down z")
T.check(b.anim.move==52 and #b.anim.shows==1,"Ember selected from the menu")
T.eq(A.hp(b,b.foe),15,"no visible damage at move selection")
keys(b,"z z z x")
b:mousepressed(80,40,1)
T.eq(b.turns,1,"input during an attack does not start another turn")
wait(b,function(q) return q.anim and q.anim.mon==q.foe end)
T.eq(b.anim.move,33,"enemy Tackle")
T.eq(count(1937),4,"all Ember repeats play exactly once")
T.eq(count(1789),1,"resisted damage")
wait(b,choose)
T.eq(count(1833),1,"opponent move cue")
T.eq(count(1790),1,"normal damage")
T.check(b:useItem(4),"throw a Ball")
T.eq(b.anim.kind,"capture","capture starts before result")
T.check(not b.result and not b.player.caught["74"],"capture pending")
wait(b,function(q) return q.result end)
T.same({b.result,count(1533),count(1801)},{"caught",3,1},"three shakes and one click")
T.check(b.caughtBall==4 and b.player.caught["74"] and #b.player.party==2,"catch applied once")

b=new()
wait(b,choose)
cues={}
b.foe.hp=1
local before=b.ally.experience
keys(b,"z z z")
local struck=b.anim
audio.hold=true
wait(b,function(q) return q.anim and q.anim~=struck and q.anim.bars[q.foe] and q.anim.bars[q.foe].faint end)
T.check(struck.bars[b.foe] and not struck.bars[b.foe].faint and A.hp(b,b.foe)==0,"it stands with an empty bar until all is said")
local attack=b.anim
bar=attack.bars[b.foe]
wait(b,function() return attack.frame==bar.faint end)
T.same(cues[#cues],{74,"faint"},"pitched faint cry")
b:update(0.1)
T.check(attack.frame==bar.faint and count(1795)==0,"sink waits for the cry")
audio.hold=false
wait(b,function() return attack.frame>=bar.sink+1 end)
local pose=Motion.pose(b,b.foe)
T.same({pose.height,pose.scale,pose.y},{48,1,10},"eight-pixel sink after landing, no sprite squash")
T.eq(count(1795),1,"sink sound once")
wait(b,function(q) return q.player.experience>before end)
T.eq(select(2,A.expStatus(b)),before,"faint message keeps the pre-reward bar")
wait(b,function(q) return q.anim and q.anim.kind=="exp" end)
T.eq(select(2,A.expStatus(b)),before,"gain message starts without a jump")
wait(b,function(q) return q.printer.done end)
T.eq(count(1803),0,"the EXP sound waits for the gain message to finish printing")
T.eq(select(2,A.expStatus(b)),before,"gain message prints before the fill")
wait(b,function() return count(1803)>0 end)
b:update(1/30)
local _,progress=A.expStatus(b)
T.check(progress>before and progress<b.player.experience,"bar advances through intermediate EXP")
wait(b,function(q) return q.result and not q.anim end)
T.eq(select(2,A.expStatus(b)),b.player.experience,"final bar matches saved EXP")
T.eq(b.result,"won","faint progresses to rewards")
T.eq(count(1803),1,"EXP gain")
T.eq(count(-1803),1,"EXP sound stops")

b=new()
wait(b,choose)
b.followerSlot=nil
A.send(b,b.ally)
T.check(b.anim.ball==4 and A.center(b,b.ally).x==64,"Ball entry preserves the normal center")
A.advance(b,3)
b.foe.hp=12
cues={}
A.action(b,b.foe,b.ally,Rules.move(cart,45,{}),762,12,b.ally.hp)
A.advance(b,5)
T.same({cues[1],cues[2]},{{74,9},{74,10}},"Growl uses the attacker twice with different cry patterns")
T.eq(count(2058),1,"stat drop sound")
A.throw(b,4,0)
a=b.anim
a.frame=a.result-1
T.eq(Motion.pose(b,b.foe),nil,"foe stays inside the Ball until breakout")
a.frame=a.result+8
T.check(Motion.pose(b,b.foe),"breakout restores the foe")

-- Multi-level EXP animation uses per-stat ivs when present.
b=new()
wait(b,choose)
b.player.party[b.active].iv=nil
b.player.party[b.active].ivs={31,0,0,0,0,0}
local prevMon=Rules.mon(cart,155,5,nil,{},{31,0,0,0,0,0})
local midMon=Rules.mon(cart,155,6,nil,{},{31,0,0,0,0,0})
local fallbackMid=Rules.mon(cart,155,6,nil,{},15)
local endMon=Rules.mon(cart,155,7,nil,{},{31,0,0,0,0,0})
prevMon.experience=prevMon.growth.u32(4*5)
endMon.experience=endMon.growth.u32(4*7)+1
prevMon.hp,endMon.hp=prevMon.maxHp,endMon.maxHp
b.ally=endMon
A.experience(b,prevMon)
T.check(midMon.maxHp~=fallbackMid.maxHp,"test fixture distinguishes 31 HP IV from 15 fallback")
T.eq(#b.anim.gauges,3,"multi-level EXP creates one gauge per level crossed")
T.eq(b.anim.gauges[2].mon.maxHp,midMon.maxHp,"intermediate level uses record.ivs for maxHp")
T.eq(b.anim.gauges[2].mon.hp,midMon.maxHp,"intermediate level scales current HP with ivs maxHp")
T.finish()
