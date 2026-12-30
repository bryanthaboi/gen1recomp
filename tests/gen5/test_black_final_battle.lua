-- Prepared castle encounters only. Run the battle and party sections
-- of the player's script without running the cinematics or granting flags.
-- Use WHITE_ROM and pass "white" to exercise the other trainer and catch.
local version=...=="white" and "white" or "black"
local path=os.getenv(version:upper().."_ROM")
if not path or path=="" then return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness")
local species=version=="white" and 644 or 643
local caughtKey=tostring(species)
require("src.core.GameVersion").set(version)
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"),version)
file:close()
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local Profile=require("src.core.game5.Profile")
local Script=require("src.core.game5.script.Script")
local commands=require("src.core.game5.script.Commands")
local b=g.battle
local Press=require("src.core.game5.battle.Press")
local chooseBall=require("tests.support.black_ball")
local zone=g.field:zone("zone:278")
local r=require("src.import.gen5.Binary").reader(cart:member("a/0/5/7",zone.script))
local p,s
local function prepare(count)
  p=Profile.new(version)
  p.name,p.stage,p.starter="Test",5,495
  for i,id in ipairs({445,497,506,504,510,513}) do
    if i<=count then p.party[i]=b:mon(id,100,31) end
  end
  p.inventory[1]=1
  g.player=p
  g.field:clearAnimation()
  g:place(assert(g.field:warp(p,zone.id,0)))
  s=setmetatable({g=g,zone=zone,member=zone.script,bank=zone.text,r=r,
    temp={},calls={},stack={},slots={},moves={},base=0x42},Script)
end

-- Use the regular interpreter's operands and branches, including relative
-- jumps inside the complete party decision subroutine. Stop on its return.
local function run(start,stop)
  s.pc=start
  for _=1,512 do
    if s.pc==stop or not stop and #s.calls==0 and r.u16(s.pc)==5 then return end
    s.at=s.pc
    s.op=s:word()
    assert(commands[s.op],("missing %x at %x"):format(s.op,s.at))(s)
    if s.done then return end
  end
  error("castle command limit")
end
local function play(fn,action)
  g:event(fn)
  for _=1,3000 do
    if not g.script then return end
    if g.mode=="dialogue" then g:press("a")
    elseif g.mode=="battle" and Press.busy(b) then g:step(1/60)
    elseif g.mode=="battle" and b.mode=="message" then g:press("start")
    elseif g.mode=="battle" or g.mode=="confirm" or g.mode=="services" then
      if g.mode=="confirm" and g:printing() then g:press("a") end
      assert(action,"unexpected input "..g.mode)()
    else g:step(1/60) end
  end
  error("castle input limit "..g.mode)
end
local function wild(action)
  -- The script checks capacity, constructs the encounter flags, selects
  -- the species, handles defeat, and decides whether to remove the actor.
  play(function() run(0xcae) end,action)
  T.eq(not not p.flags[0x133],s.result=="caught","only capture sets the story flag")
end
local function capture()
  if b.mode=="commands" then
    if b.cursor~=2 then g:press("left") end
    g:press("a")
  else
    local key=chooseBall(b.sack,1)
    g:press(key=="z" and "a" or key)
  end
end
local function count(mon)
  local n=0
  for _,m in ipairs(p.party) do if m==mon then n=n+1 end end
  for _,box in pairs(p.boxes) do
    for _,m in pairs(box) do if m==mon then n=n+1 end end
  end
  return n
end
local function decide(keys)
  local i=0
  play(function() run(0xb36,0xb4f) end,function()
    i=i+1
    local key=assert(keys[i],"unexpected party prompt")
    if key=="yes" or key=="no" then
      assert(g.mode=="confirm")
      if g.cursor~=(key=="yes" and 1 or 2) then g:press("down") end
      g:press("a")
    else
      assert(g.mode=="services")
      g:press(key)
    end
  end)
  T.eq(i,#keys,"decision consumed only the requested inputs")
end

prepare(1)
run(0x1a77)
T.eq(s:read(0x8010),0,"empty storage requires capture")
wild(function() g:press("down") g:press("a") end)
T.check(s.result=="run" and s:read(0x8010)==1 and #p.party==1 and not p.flags[661],
  "leave the dragon available")
wild(function() g:press("a") end)
T.check(s.result=="win" and s:read(0x8010)==2 and not p.caught[caughtKey],"defeat is not a capture")
wild(capture)
local dragon=b.foe
T.check(s.result=="caught" and s:read(0x8010)==0 and dragon.id==species and dragon.level==50,"retry capture")
T.check(p.flags[661] and p.caught[caughtKey] and p.party[2]==dragon and dragon.ball==1,"record the actual catch")
decide({})
T.check(p.party[1]==dragon and count(dragon)==1,"open slot leads without a second copy")

prepare(6)
local older=b:mon(species,50,31)
p.boxes[1]={[1]=older}
wild(capture)
dragon=b.foe
T.check(p.boxes[1][2]==dragon and #p.party==6,"full party capture uses next free slot")
decide({"yes","b","yes"})
T.check(p.boxes[1][2]==dragon and count(dragon)==1,"cancel selector and confirm leaving boxed")

prepare(6)
local first,third=p.party[1],p.party[3]
p.boxes[1]={[1]=older}
third.nickname="Scout"
wild(capture)
dragon=b.foe
decide({"yes","down","a","no","yes","down","a","yes"})
T.eq(s.slots[2],"Scout","confirmation names the selected party member")
T.check(p.party[1]==dragon and p.party[3]==first and p.boxes[1][2]==third,"confirmed exchange")
T.check(p.boxes[1][1]==older and count(dragon)==1 and count(third)==1 and count(first)==1,
  "leave earlier boxed records intact")
T.check(Profile.valid(p,g.field,b),"valid post-exchange profile")

-- Let the two supplied trainer commands create their own teams. Use
-- normal move selection and switches until the engine resolves each.
local function attack()
  if b.mode=="party" then
    if b.p.party[b.cursor].hp>0 and b.p.party[b.cursor]~=b.hero then g:press("a")
    else g:press("right") end
  elseif b.mode=="moves" then
    local move=b.hero.moves[b.cursor]
    if b:canUse(b.hero,move) and b:move(move.id).power>0 then g:press("a")
    else g:press("right") end
  elseif b.mode=="learn" then g:press("b")
  else g:press("a") end
end
local function trainer(heal,start,stop,id,lead)
  play(function()
    run(heal,heal+2)
    T.check(p.party[1].hp==p.party[1].maxHp,"script heal before "..id)
    run(start,stop)
  end,attack)
  T.check(b.opponent.id==id and #b.foes==6 and b.foes[1].id==lead,"trainer roster "..id)
  T.check(s.result=="win" and s:read(0x8010)==1,"trainer result "..id)
  T.check(#p.party==6 and count(dragon)==1 and count(third)==1,"roster after "..id)
end
trainer(0xbd4,0x95c,0x98d,version=="white" and 586 or 587,version=="white" and 643 or 644)
trainer(0x1035,0x1186,0x1192,232,563)

prepare(6)
for i=1,6 do p.party[i]=b:mon(495,5,0) end
wild(capture)
dragon=b.foe
decide({"no","yes"})
play(function()
  run(0xbd4,0xbd6)
  run(0x95c,0x98d)
  if s:read(0x8010)==0 then run(0x9ed,0x9ef) end
end,attack)
T.check(s.result=="lose" and s.done and p.map=="home","trainer loss invokes blackout")
T.check(p.flags[0x133] and #p.party==6 and p.boxes[1][1]==dragon and count(dragon)==1,
  "trainer loss preserves boxed catch")

-- Only simultaneous exhaustion of party and box capacity selects the
-- exception. Drive the supplied predicate without changing story flags.
prepare(6)
for box=1,24 do
  p.boxes[box]={}
  for i=1,30 do p.boxes[box][i]=b:mon(504,5,0) end
end
run(0x1a77)
T.eq(s:read(0x8010),1,"no space anywhere")
local attempted=false
wild(function()
  if not attempted then
    capture()
    attempted=b.mode=="bag" and not b.sack.line
  elseif b.mode=="bag" then for _=1,4 do if b.mode=="bag" then g:press("b") end end
  else g:press("down") g:press("a") end
end)
T.check(attempted and s.result=="run" and p.inventory[1]==1 and not p.caught[caughtKey] and p.flags[661],
  "full storage removes the actor without spending a ball or inventing a capture")
local last=table.remove(p.party)
run(0x1a77)
T.eq(s:read(0x8010),0,"party space alone permits capture")
p.party[6]=last
p.boxes[24][30]=nil
run(0x1a77)
T.eq(s:read(0x8010),0,"last box space alone permits capture")

prepare(1)
p.party[1]=b:mon(495,5,0)
wild(attack)
T.check(s.result=="lose" and s.done and p.map=="home" and not p.caught[caughtKey],"blackout on defeat")
T.check(#p.party==1 and p.party[1].hp==p.party[1].maxHp and not next(p.boxes),"loss leaves no copy")
g:reset()
T.finish(cart.soundProfile.name.." castle battles")
