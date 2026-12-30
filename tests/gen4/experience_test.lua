-- Who gets how much EXP, and what is shown for it: one level at a time, with
-- its numbers and its moves.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/experience_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold experience")
local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Battle=require("src.core.game4.battle.Battle")
local Evolution=require("src.core.game4.Evolution")
local Identity=require("src.core.game4.Identity")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")

local function record(species,level,extra)
  local r={species=species,level=level,moves={33},pid=0,friendship=100,pp={},ot="Ethan",otId=1}
  for k,v in pairs(extra or {}) do r[k]=v end
  Identity.prepare(cart,r)
  Roster.store(r,Roster.mon(cart,r))
  return r
end
local function player(...) return {name="Ethan",trainerId=1,map=33,money=0,settings={2,1,0},party={...},box={},
  seen={},caught={},inventory={},flags={},badges=0,badgeSet={}} end
local function gained(p,before)
  local out={}
  for i,r in ipairs(p.party) do out[i]=r.experience-before[i] end
  return out
end
local function line(id,values) return (Rules.message(cart,197,id,values,true):gsub("[\r\f]+$",""):gsub("[\r\f]"," ")) end

-- The opponent faints with these in the party. fought says who took part.
local function award(p,foe,fought,trainer)
  local before={}
  for i,r in ipairs(p.party) do before[i]=r.experience end
  local b=trainer and Battle.trainer(cart,p,trainer) or Battle.new(cart,p,foe[1],foe[2])
  local texts={}
  b._display=function(self,text,...) texts[#texts+1]=text return Battle._display(self,text,...) end
  b.participants={}
  for _,i in ipairs(fought) do b.participants[i]=true end
  local worth=math.floor(b.foe.yield*b.foe.level/7)
  b.foe.hp=0
  local over
  b:_countOut({side=2,slot=1,mon=b.foe},function() b:_reward(function() over=true end,true) end)
  for _=1,400 do
    if over then break end
    b:update(1)
  end
  T.check(over,"it comes to an end")
  return gained(p,before),worth,texts,b
end

do
  local p=player(record(143,50),record(143,50),record(143,50))
  local got,worth,texts=award(p,{16,20},{1})
  T.same(got,{worth,0,0},"alone it gets everything")
  T.same(texts,{line(31,"PIDGEY"),line(1,{"SNORLAX",tostring(worth)})},"which it says after the fall")
  got,worth=award(p,{16,20},{1,3})
  T.same(got,{math.floor(worth/2),0,math.floor(worth/2)},"two share")
  p.party[3].hp=0
  got,worth=award(p,{16,20},{1,3})
  T.same(got,{worth,0,0},"who fainted has no share")
  p.party[3].hp=1
  p.party[2].item=216
  got,worth=award(p,{16,20},{1})
  local half=math.floor(worth/2)
  T.same(got,{half,half,0},"an Exp. Share takes half")
  p.party[3].item=216
  got,worth,texts=award(p,{16,20},{1,2})
  T.same(got,{math.floor(half/2),math.floor(half/2)*2,math.floor(half/2)},"with two of them, and one that fought too")
  T.eq(#texts,4,"one message each")
  p.party[2].item,p.party[3].item=231,nil
  got,worth=award(p,{16,20},{2})
  T.same(got,{0,math.floor(worth*150/100),0},"a Lucky Egg")
  p.party[2].item=nil
  p.party[1].ot,p.party[1].otId="Rudy",7
  got,worth,texts=award(p,{16,20},{1})
  T.eq(got[1],math.floor(worth*150/100),"a traded one learns faster")
  T.eq(texts[2],line(2,{"SNORLAX",tostring(got[1])}),"and there is another message for it")
  p.party[3].evs=nil
  got,worth=award(p,{},{1,2},20)
  T.same(got,{math.floor(math.floor(math.floor(worth/2)*150/100)*150/100),math.floor(math.floor(worth/2)*150/100),0},
    "a trainer's is worth half as much again")
  T.same(p.party[3].evs,nil,"nothing learned without a share")
  T.check(p.party[1].evs and p.party[1].evs[4]>0,"Pidgey teaches Speed")
  p=player(record(143,100),record(143,50,{item=216}))
  got,worth,texts=award(p,{16,20},{1})
  T.same(got,{0,math.floor(worth/2)},"level 100 is the end")
  T.eq(#texts,2,"without a message")
  T.eq(p.party[1].evs,nil,"and nothing more to learn")
end

-- ------- levels
do
  -- Two levels at once: a message for each, and the moves of exactly those.
  local r=record(16,4,{moves={33}})
  local p=player(r)
  local _,_,texts=award(p,{143,9},{1})
  T.check(r.level>5,"several levels: "..r.level)
  local grew=0
  for _,text in ipairs(texts) do for level=5,r.level do if text==line(3,{"PIDGEY",tostring(level)}) then grew=grew+1 end end end
  T.eq(grew,r.level-4,"each has its message")
  T.eq(r.friendship,100+3*(r.level-4),"and makes friends")
  local mon=Roster.mon(cart,r)
  T.same({r.maxHp,r.counted},{mon.maxHp,nil},"the numbers are those of its level, with what it learned")
  T.check(r.moves[2]==28,"Sand-Attack at level 5")
end

-- ------- on screen
do
  local r=record(155,5,{moves={33,43},experience=nil})
  r.experience=Roster.mon(cart,r).growth.u32(4*6)-1
  local p=player(r)
  local cues={}
  local audio={effect=function(_,id) cues[#cues+1]=id end,stopEffect=function() end,cry=function() end,
    fanfare=function(_,id) cues[#cues+1]="fanfare "..id end,fanfarePlaying=function() return false end,
    cryPlaying=function() return false end}
  local b=Battle.new(cart,p,16,3)
  b.animated,b.audio,b.foe.hp=true,audio,0
  b:_advance()
  local pages={}
  local waited=0
  for _=1,30*60 do
    if b.phase=="done" then break end
    local window=b.levelWindow
    if window and not b.anim and (not b.printer or b.printer.done) then
      waited=waited+1
      -- It stays up as long as nobody presses anything.
      if waited==90 then
        waited=0
        pages[#pages+1]=window.totals and "totals" or "changes"
        if not window.totals then
          T.same({window.old.level,window.new.level},{5,6},"from level 5 to 6")
          T.eq(window.new.maxHp,Roster.mon(cart,r).maxHp,"with its new HP")
        end
        b:keypressed("z")
      end
    else b:update(1/30) end
    b:update(0)
  end
  T.eq(b.phase,"done","the battle ends")
  T.same(pages,{"changes","totals"},"what changed, then what it is now")
  T.eq(r.level,6,"level 6")
  T.check(b.ally.level==6 and b.ally.maxHp==r.maxHp,"on the field as well")
  local fanfare,selected=0,0
  for _,cue in ipairs(cues) do
    if cue=="fanfare 1184" then fanfare=fanfare+1 elseif cue==1500 then selected=selected+1 end
  end
  T.check(fanfare>=1 and selected==2,"a fanfare, and a sound for each page")
end

-- ------- evolution waits for the end of the battle
do
  local p=player(record(155,13))
  p.party[1].experience=Roster.mon(cart,p.party[1]).growth.u32(4*14)-1
  local result
  local b=Battle.new(cart,p,16,5,function(r) result=r end)
  b.foe.hp=0
  b:_advance()
  for _=1,60 do
    if result then break end
    T.eq(p.party[1].species,155,"not before the end")
    b:update(1)
  end
  T.same({result,p.party[1].level,p.party[1].species},{"won",14,156},"then it evolves")
  T.check(Evolution.target(cart,p,p.party[1])==nil,"once")
end

-- ------- a faint
do
  for _,case in ipairs({{10,100-1},{39,100-1},{40,95}}) do
    local p=player(record(16,10))
    local b=Battle.new(cart,p,143,case[1])
    b:_mourn({side=1,slot=1,mon=b.ally})
    T.eq(p.party[1].friendship,case[2],"beaten by level "..case[1])
  end
end
T.finish()
