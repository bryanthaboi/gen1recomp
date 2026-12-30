local T=require("tests.harness").suite("HeartGold battle sequence")
local Input=require("src.core.Input")
local Battle=require("src.core.game4.battle.Battle")
local A=require("src.core.game4.battle.Animation")
local P=require("src.core.game4.battle.Printer")
local Motion=require("src.core.game4.battle.MotionView")
local old=Input.state
Input.state={}
local b={animated=true,player={settings={1}},message="é!\nAB"}
P.start(b,5)
P.advance(b,5/30)
T.eq(P.visible(b),"é","print one complete glyph at MID")
P.advance(b,1/30)
T.eq(P.visible(b),"é","four VBlanks per character")
P.advance(b,1/30)
T.eq(P.visible(b),"é!","second character")
T.check(P.press(b),"tap accelerates this message")
P.advance(b,1/30)
T.eq(P.visible(b),"é!\nA","fast reveal handles line breaks")
T.check(P.advance(b,1/30)>0 and b.printer.done,"tick remainder passes to the action")
for speed,frames in ipairs({16,8,2}) do
  b.player.settings[1]=speed-1
  P.start(b,0)
  P.advance(b,(frames-.5)/30)
  T.check(not b.printer.done,"speed "..speed.." waits before last glyph")
  P.advance(b,.5/30)
  T.check(b.printer.done,"speed "..speed.." releases the printer")
end
Input.state=old
local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local function roll(n) return n==65536 and 1 or math.max(1,math.floor(n*.4)) end
local tick,cries,sounds=-5,{},{}
local player={map=33,x=665,z=404,starter=155,level=5,settings={1,0,0}}
local game={player=player,dualScreen=true,world={tile=function() return 2 end},
  followerVisible=function() return true end,
  audio={effect=function(_,id) sounds[id]=tick end,cry=function(_,id) cries[id]=tick end}}
local function untilTick(t)
  while tick<t do tick=tick+.5; b:update(1/60) end
end
b=Battle.new(cart,player,16,3)
b.foe=require("src.core.game4.battle.Rules").mon(cart,16,3)
b.entryHP=b.foe.hp
b.random=roll
b:start(game)
untilTick(90)
T.eq(#b.anim.clouds,16,"two grass sweeps use all five and eleven emitters")
T.check(b.anim.clouds[1].field and b.anim.clouds[16].origin.x>256,"orthographic foreground starts on the right")
untilTick(130)
T.check(Motion.slide(b)>0 and Motion.slide(b)<256,"foreground overlaps sliding trainers")
untilTick(149)
T.same({sounds[2127],sounds[2128],cries[16]},{88,110,149},"sweeps and Pidgey cry, from first flash")
untilTick(170)
T.eq(P.visible(b),"A","wild encounter line starts after the pose")
untilTick(214)
T.eq(P.visible(b),b.message,"wild message finished")
untilTick(286)
T.eq(P.visible(b),"G","send-out message begins")
T.check(not b.playerPose.throw,"trainer waits for the send-out message")
untilTick(319)
T.check(b.playerPose.throw and b.anim.ticks,"partner walks in")
untilTick(389)
T.eq(cries[155],352,"Cyndaquil cry")
T.eq(b.phase,"choose","prompt after 12.97 seconds")
-- Bottom-screen coordinates, measured in the host's 512x384 canvas.
b:mousepressed(240,166,1)
T.eq(b.menu,"moves","one touch activates Fight directly in dual mode")
tick=0
b:mousepressed(128,96,1)
T.eq(b.turns,1,"single touch confirms Tackle")
T.eq(P.visible(b),"What will CYNDAQUIL do?","prompt remains during button response")
untilTick(14)
T.eq(P.visible(b),"C","move message begins")
untilTick(56)
T.eq(P.visible(b),"CYNDAQUIL used\nTackle!","new line takes a printer step")
untilTick(77)
T.eq(b.anim.frame,b.anim.hit,"Tackle impact")
T.check(#select(2,A.show(b)).parts>0,"sparks on the target")
untilTick(106)
T.eq(Motion.pose(b,b.foe),nil,"damage flicker follows sparks")
untilTick(123)
local hp,fill=A.hp(b,b.foe)
T.eq(hp,15,"numeric HP rounds up on damage")
T.eq(math.floor(48*fill/b.foe.maxHp),47,"first pixel removed independently")
untilTick(138)
T.eq(A.hp(b,b.foe),10,"16 pixels lost on a five HP hit")
untilTick(154)
T.eq(P.visible(b),"T","foe attack text")
untilTick(229)
T.eq(b.anim.frame,b.anim.hit,"foe attack impact")
untilTick(299)
T.eq(b.phase,"choose","two attacks resolve in 9.97 seconds")
T.same({b.ally.hp,b.foe.hp},{16,10},"real damage resolved exactly once")

-- Held input only speeds the printer. With Scene off, the ROM script is
-- skipped, but a turn still waits for each HP bar and returns to a prompt.
Input.state={a=true}
player.settings[2]=1
b:keypressed("z")
b:keypressed("z")
b:keypressed("z")
T.check(b.anim and not b.anim.move and not b.anim.shows,"Scene off bypasses the pictures of Tackle")
untilTick(326)
T.check(b.printer.done and b.anim,"held A finishes the text before the damage sequence")
untilTick(490)
T.check(b.phase=="choose" and b.turns==2,"no repeated turn on held A")
Input.state=old
T.finish()
