-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/recorder_test.lua
-- Battle Videos: battles of every kind the Frontier has are recorded and
-- fought again to the same end, and what doesn't fit any more is refused.
-- recorder_desk_test has the Frontier's scripts, recorder_app_test the item.
local T=require("tests.harness").suite("HeartGold Battle Videos")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Encoder=require("src.core.SaveData")
local Fight=require("src.core.game4.frontier.Fight")
local Profile=require("src.core.game4.Profile")
local Recording=require("src.core.game4.battle.Recording")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local Save=require("src.core.game4.recorder.Save")
local Video=require("tests.gen4.support.video")
local eq,check=T.eq,T.check

local function copy(value) return Encoder.decode(Encoder.encode({v=value})).v end

-- ------- the random numbers are the cartridge's
local draw,at=Recording.random(1)
draw()
eq(at.seed(),1103515245+24691,"BattleSystem_Random")
local state=at.seed()
draw()
-- The same in small steps.
local by=0
for bit=0,31 do if math.floor(1103515245/2^bit)%2==1 then by=(by+state*2^bit%2^32)%2^32 end end
eq(at.seed(),(by+24691)%2^32,"in 32 bits")
eq(at.count(),2,"two of them")
for _=1,200 do
  local n=draw(6)
  check(n>=1 and n<=6 and n%1==0,"one to a limit")
  n=draw(0,3)
  check(n>=0 and n<=3,"or between two")
end

-- ------- all kinds, played by chance
local seen={}
for seed=1,64 do
  local video,battle=Video.fight(cart,seed)
  local kept=copy(video)
  local ok=Recording.check(cart,kept)
  check(ok,"battle "..seed.." goes the same way again: "..video.log)
  check(Recording.valid(kept),"and can be kept")
  if battle.gaveUp then seen.r=true end
  for word in video.log:gmatch("%a%d?") do seen[word]=true end
  eq(Encoder.encode({v=video}),Encoder.encode({v=kept}),"nothing about it changes in a save")
end
for _,word in ipairs({"m0","m1","m2","m3","m4","s1","s2","s3","s4","r"}) do check(seen[word],"somebody chose "..word) end

-- ------- the one that is shown goes the same way as the one that isn't
local function show(video)
  local why
  local b,deck=Recording.play(cart,video,{1,1,0},function(reason) why=reason end)
  b.audio=setmetatable({fanfarePlaying=function() return false end},{__index=function() return function() end end})
  b:intro()
  for _=1,60000 do
    if why or b.phase=="done" then break end
    if b.phase=="choose" and not b.anim then deck:choose() else b:update(1/30) end
  end
  return deck,why,b
end
for seed=1,8 do
  local video=Video.fight(cart,seed)
  local deck,why=show(copy(video))
  eq(why,nil,"battle "..seed.." with pictures")
  eq(deck.sum,video.sum,"is the same battle")
  eq(deck.result,video.result,"with the same end")
end

-- ------- Struggle, Encore and a move of several turns
local video=Video.fight(cart,3,{party=function(party)
  for _,record in ipairs(party) do record.pp={} for _,move in ipairs(record.moves) do record.pp[tostring(move)]=0 end end
end})
check(video.log:find("m5"),"Struggle has a word of its own")
check(Recording.check(cart,copy(video)),"and is fought again")

-- ------- a target that was picked by chance and taken back
do
  local b,app=Video.start(cart,5,{party=function(party) party[1].moves={200,200,200,200} party[1].pp=nil end})
  local function ask() for _=1,2000 do if b.phase=="choose" then return end b:update(4) end error("nothing is asked") end
  ask()
  b:_select() b:_select()
  eq(b.menu,"moves","the first one attacks")
  b:_select() b:_select()
  eq(b.commandSlot,2,"Outrage picks its own target")
  b:keypressed("x")
  eq(b.commandSlot,1,"but B takes it back")
  check(b:switch(1,false)==false,"it can't take its own place")
  b:_act() ask()
  eq(b.menu,"options","nor does it give up")
  b:keypressed("x") ask()
  for _=1,60000 do
    if b.phase=="done" then break end
    Video.step(b)
  end
  check(app.record.video.log:match("^%S+%+%d"),"the random number still counts")
  check(Recording.check(cart,copy(app.record.video)),"and all goes the same way again")
end

-- ------- what doesn't fit is refused
local good=Video.fight(cart,5)
local function refused(change,what)
  local other=copy(good)
  change(other)
  local ok,why=Recording.check(cart,other)
  check(not ok and why==Recording.corrupted,what.." is refused")
end
refused(function(v) v.version=v.version+1 end,"a video of another version")
refused(function(v) v.seed=v.seed+1 end,"another start of the random numbers")
refused(function(v) v.log=v.log:gsub("%S+$","") end,"one that lacks its last choice")
refused(function(v) v.log="m99 "..v.log end,"a choice that can't be")
refused(function(v) v.trainer.mons[1].change.set.attack=v.trainer.mons[1].change.set.attack+40 end,"a stronger opponent")
refused(function(v) v.party[1].moves[1]=1000 end,"a move that isn't there")
refused(function(v) v.result=v.result=="won" and "lost" or "won" end,"another end")
-- Another version of the rules: critical hits come more often.
local real=Rules.stat
check(Recording.check(cart,copy(good)),"it was fine before")
local Data=require("src.core.game4.battle.Data")
local move=Rules.move
local function stronger(c,id,pp)
  local out=move(c,id,pp)
  if out and out.power and out.power>0 then out.power=out.power+30 end
  return out
end
Rules.move,Data.move=stronger,stronger
local ok=Recording.check(cart,copy(good))
Rules.move,Data.move=move,move
check(not ok,"with other moves in the game it is refused")
check(Recording.check(cart,copy(good)),"and fine again with the old ones")
eq(real,Rules.stat,"nothing else was touched")

-- ------- 1024 choices are all there is room for
local limit=Recording.limit
Recording.limit=6
local long=Video.fight(cart,4)
local fine,why=Recording.check(cart,copy(long))
Recording.limit=limit
local _,words=long.log:gsub("%S+","")
eq(words,3,"no more are kept")
check(fine and why==Recording.long,"it plays as far as it goes")

-- ------- what a place does before the start comes back
local patched=Video.fight(cart,7)
check(patched.patch and patched.patch.states[1].trickRoom=="ever","without an end")
eq(patched.patch.weather,"rain","under its weather")
local again=Recording.play(cart,copy(patched),{},function() end)
eq(again.weather,"rain","which is there again")
eq(again.field.trickRoom,math.huge,"and never ends")
eq(again.trainer.party[1].status,"poison","as is what the opponent suffers from")

-- ------- in the save
local p=Profile.new(0,"Ethan")
eq(Save.video(p),nil,"nothing at first")
eq(Save.scheme(p),0,"in the first colours")
check(not Save.keep(p,nil,1,0,3,function() error("written") end),"no battle, no video")
check(not Save.keep(p,copy(good),1,0,3,function() return false end) and not Save.video(p),"nor when the game can't be saved")
check(Save.keep(p,copy(good),1,1,12345,function() return true end),"kept")
eq(Save.video(p).type,16,"a double battle of the Tower")
eq(Save.video(p).streak,9999,"up to 9999")
check(not Save.keep(p,copy(long),5,0,3,function() return false end) and Save.video(p).type==16,"a failure leaves the old one")
for _,row in ipairs({{1,0,15},{1,1,16},{1,2,17},{1,3,17},{1,4,15},{1,5,15},{1,6,17},{2,0,18},{2,1,19},{2,2,20},{2,3,20},
    {3,0,21},{3,1,22},{3,2,23},{4,0,27},{4,1,28},{4,3,29},{5,0,24},{5,1,25},{5,2,26},{6,0,30},{6,1,31},{6,3,32}}) do
  eq(Save.type(row[1],row[2]),row[3],"place "..row[1].." kind "..row[2])
end
local bad=copy(p.recorder)
bad.video.party="none"
check(Save.valid(p.recorder) and not Save.valid(bad) and not Save.valid({scheme=7}) and not Save.valid({}),"nothing else is taken")
Save.delete(p)
eq(Save.video(p),nil,"and deleted")
check(Save.valid(p.recorder),"with the colours still there")

-- ------- who is in the picture
local cast,four=Recording.cast({type=15,party={{species=1},{species=2,form=3}},trainer={mons={{species=7}}}})
check(not four and cast[2].form==3 and cast[7].species==7 and not cast[3],"two rows of six")
cast,four=Recording.cast({type=17,party={{species=1}},partner={mons={{species=2}}},trainer={mons={{species=3}}},second={mons={{species=4}}}})
check(four and cast[1].species==1 and cast[4].species==2 and cast[7].species==3 and cast[10].species==4,"or four of three")

-- A question about giving up doesn't undo what the first of two was told.
local b=Video.start(cart,1)
while b.phase~="choose" do b:update(4) end
b:_select() b.cursor=1 b:_select() b.cursor=1 b:_select()
if b.menu=="target" then b:_select() end
eq(b.commandSlot,2,"the second is asked")
b:_act()
while b.phase~="choose" do b:update(4) end
b.cursor=2 b:_select()
eq(#b.pendingCommands,1,"the first keeps its command after a no")
eq(b.commandSlot,2,"and the second is asked again")
eq(Roster.eligibleCount(b.player),4,"nobody was hurt")
T.finish()
