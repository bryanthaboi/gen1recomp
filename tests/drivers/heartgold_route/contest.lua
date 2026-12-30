-- Phases: contesttuesday contestthursday contestsaturday contestsunday
-- The Bug-Catching Contest from a finished adventure: with a catch until time
-- is up, without one by RETIRE, with a full party until the Balls are gone,
-- and a day without a Contest. Ends in the Center of Goldenrod City.
local BugContest=require("src.core.game4.field.BugContest")
local Swap=require("src.core.game4.BugContestSwap")
local GATE,PARK,CONTEST,CENTER=102,96,487,185
local RUNNING,OTHERS,DONE,WON,HELD=2451,351,2727,321,0x4058
local BALL=BugContest.ball

return function(game,P)
  local p,walk=P.player,P.walk
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local var,flag,count,told,hush=S.var,S.flag,S.count,S.told,S.hush
  local phases={}
  local function names()
    local list={}
    for i,mon in ipairs(p.party) do list[i]=mon.species.."/"..tostring(mon.pid or mon.personality or "").."/"..mon.level end
    return table.concat(list," ")
  end
  local function boxed()
    local n=0
    for _ in pairs(p.box) do n=n+1 end
    return n
  end
  local function rest() walk(CENTER,8,13,"up") end
  -- What was judged is gone when the prizes are over.
  local judged
  local function watch()
    if p.contest and p.contest.prize then judged=p.contest end
    local m=game.menu
    if getmetatable(m)~=Swap then return false end
    if m.phase=="ask" then P.tap(S.keep and "x" or "z")
    elseif m.phase=="wait" then P.tap("z")
    else P.tick() end
    return true
  end
  local function officer() walk(GATE,24,4,"up") end
  -- In by the gate at Route 35, on the hour of the run.
  local function enter(wday,rules)
    P.later(((wday-os.date("*t").wday)%7)*86400)
    walk(76,366,336)
    assert(not flag(DONE),"A new day")
    S.screen,judged=watch,nil
    -- No twice: to the Contest, and to the one Pokémon.
    for _,question in ipairs({rules,"246/10"}) do
      hush()
      S.no={[question]=true}
      officer()
      told(question,question=="246/10" and "246/28" or "246/17")
      S.no={}
      assert(p.map==GATE and not p.contest,"Not in the Contest")
      walk(GATE,24,6)
    end
    local before=names()
    officer()
    told(rules,"246/10","246/13","246/14","246/15")
    assert(p.map==CONTEST and BugContest.active(p) and flag(RUNNING) and flag(OTHERS),"In the Contest")
    assert(#p.party==1 and p.contest.balls==20 and p.contest.day==wday-1,"One Pokémon and 20 Balls")
    return before
  end
  -- Each contestant who came has something to say.
  local function rivals()
    for _,other in ipairs(p.contest.opponents) do
      hush()
      P.meet(CONTEST,other.id+2)
      told("246/"..48+3*other.id)
    end
  end
  local function throw(holds)
    S.fight=function(b)
      b.random=function(n,m) if m then return math.random(n,m) end return n==65536 and not holds and n or 1 end
      if b.menu=="field" then P.tap("z") end
      P.tap("left")
      assert(b.cursor==2,"The Sport Ball")
      P.tap("z")
    end
  end
  local function bug(roll)
    S.graze(CONTEST,36,20,70,80)
    S.meet(roll,100)
  end
  -- The prizes are over: everything is back, and the next to talk to say who
  -- won. taken is what became of the catch.
  local function over(before,had,caught,full)
    assert(p.map==PARK and not p.contest and not flag(RUNNING) and not flag(OTHERS) and flag(DONE),"The Contest is over")
    assert(judged and count(judged.prize)==(had[judged.prize] or 0)+1 and var(HELD)==0,"The prize")
    assert(var(0x4118)==0 and var(0x40F7)==0 and flag(WON)==(judged.placement==0),"Nothing of it is left")
    print(("HeartGold: Contest place %d, prize %d, score %s"):format(judged.placement+1,judged.prize,tostring(judged.score)))
    local now=names()
    if caught and not full then
      assert(p.party[#p.party]==caught and now:sub(1,#before)==before and #p.party<=6,"The party and the catch")
    else assert(now==before,"The party as it was: "..before.." now "..now) end
    for _,other in ipairs(judged.opponents) do
      hush()
      P.meet(PARK,10+other.id)
      told("246/"..(flag(WON) and 50 or 49)+3*other.id)
    end
    walk(PARK,40,84)
    hush()
    officer()
    told("246/18")
    S.screen,S.fight=nil,nil
    rest()
  end
  local function bag()
    local had={}
    for i=80,300 do had[i]=count(i) end
    return had
  end

  phases.contesttuesday={needs=function()
    assert(p.badges==16 and not p.contest,"A finished adventure")
  end,run=function()
    rest()
    P.stow,P.storage=#p.party,1
    walk(CENTER,11,13,"up")
    local had,inBox=bag(),boxed()
    local before=enter(3,"246/4")
    rivals()
    throw(true)
    bug(1)
    local first=assert(p.contest.caught,"Something is caught")
    S.keep=true
    bug(1)
    assert(p.contest.caught==first and p.contest.balls==18,"The old one stays")
    S.keep=nil
    bug(1)
    local caught=p.contest.caught
    assert(caught~=first and p.contest.balls==17,"The new one stays")
    -- Not yet: neither by RETIRE nor by the door.
    hush()
    S.no={["246/3"]=true,["246/23"]=true}
    P.openMenu(1);P.settle()
    told("246/3")
    walk(CONTEST,40,85)
    P.press("down")
    if p.map==CONTEST and p.z==86 then P.press("down") end
    told("246/23","246/26")
    S.no={}
    assert(p.map==CONTEST and BugContest.active(p),"Still in the Contest")
    P.idle(21)
    told("246/0","246/29","246/32","246/32","246/32","246/47","246/42","246/43")
    assert(boxed()==inBox,"Nothing in the PC")
    over(before,had,caught)
  end}
  phases.contestthursday={needs=function() assert(not p.contest,"No Contest") end,run=function()
    local had=bag()
    local before=enter(5,"246/5")
    hush()
    P.openMenu(1);P.settle()
    told("246/3","246/29","246/47","246/42")
    assert(not judged.caught,"Nothing was caught")
    over(before,had)
  end}
  phases.contestsaturday={needs=function() assert(#p.party==6 and not p.contest,"A full party") end,run=function()
    local had,inBox=bag(),boxed()
    local before=enter(7,"246/6")
    throw(true)
    bug(1)
    local caught=p.contest.caught
    throw(false)
    hush()
    while p.contest and p.contest.balls>0 do bug(1) end
    told("246/29","246/47","246/42","246/43","246/46")
    assert(judged.caught==caught and boxed()==inBox+1,"The catch is in the PC")
    over(before,had,caught,true)
  end}
  phases.contestsunday={needs=function() assert(not p.contest,"No Contest") end,run=function()
    P.later(((1-os.date("*t").wday)%7)*86400)
    walk(76,366,336)
    hush()
    walk(GATE,23,4,"left")
    told("246/7")
    assert(p.map==GATE and not p.contest,"No Contest today")
    walk(PARK,40,80)
    rest()
  end}
  for _,phase in pairs(phases) do
    phase.after=function() assert(P.at(CENTER,8,13) and not p.contest and not flag(RUNNING),"In Goldenrod's Center") end
  end
  return phases
end
