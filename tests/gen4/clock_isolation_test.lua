-- The other games run on the FixedStep module itself. Starting HeartGold after
-- one of them in the same process must time every frame as a cold start does.
local T=require("tests.harness").suite("HeartGold clock isolation")
love=setmetatable({},{__index=require("tests.love_stub")})

-- A cold start: nothing has run on this FixedStep yet.
local function process()
  package.loaded["src.core.FixedStep"],package.loaded["src.core.Game4"]=nil,nil
  local fixed=require("src.core.FixedStep")
  fixed.clock=function() return 0 end -- never cut a fast frame short here
  return fixed,require("src.core.Game4")
end

local function frames(count,time)
  local seed,list=7,{}
  for i=1,count do
    seed=(seed*1103515245+12345)%2^31
    list[i]=time(i,seed/2^31)
  end
  return list
end
local function every(dt) return function() return dt end end
local function jitter(dt,part) return function(_,r) return dt*(1+(r-0.5)*part) end end

-- What the display reports, and the frame times that arrive.
local displays={
  {"60 Hz, no VSync",nil,every(1/60)},
  {"60 Hz, no VSync, uneven",nil,jitter(1/60,0.3)},
  {"144 Hz, no VSync",nil,every(1/144)},
  {"30 Hz, no VSync",nil,every(1/30)},
  {"60 Hz",1/60,every(1/60)},
  {"60 Hz, uneven",1/60,jitter(1/60,0.1)},
  {"60 Hz, too uneven to snap",1/60,jitter(1/60,1.2)},
  {"59.94 Hz",1/59.94,jitter(1/59.94,0.05)},
  {"120 Hz",1/120,jitter(1/120,0.1)},
  {"144 Hz",1/144,jitter(1/144,0.1)},
  {"60 Hz with stalls",1/60,function(i) return i%50==0 and 0.4 or 1/60 end},
  {"no VSync with stalls",nil,function(i) return i%50==0 and 0.4 or 1/60 end},
}

local steps
local function record(clock,out)
  out[#out+1]=("%d %.17g %s"):format(steps,clock.accum,tostring(clock.phasedFor))
end

-- Red, Gold and Emerald all drive the module like this.
local function other(fixed,times,speed,last)
  local out={}
  fixed:init(function() steps=steps+1 end)
  for _,dt in ipairs(times) do
    steps=0
    fixed.maxAccum=fixed.catchupLimit(speed,dt)
    fixed:update(dt,speed)
    record(fixed,out)
  end
  if last=="load" then fixed:discardCatchup() elseif last=="menu" then fixed:endFrame() end
  return out
end

-- The real Game4:update. Only what happens inside a step is replaced.
local function heartgold(Game4,times,speed)
  local out,total={},0
  local game=Game4.new()
  game.speedOverride,game.audio=speed,{update=function() end}
  game.step=function() steps=steps+1 end
  for _,dt in ipairs(times) do
    steps=0
    game:update(dt)
    total=total+steps
    record(game.clock,out)
  end
  return out,total,game
end

local function same(a,b)
  if #a~=#b then return false end
  for i=1,#a do if a[i]~=b[i] then return false,i end end
  return true
end
local function state(fixed)
  local out={}
  for k,v in pairs(fixed) do out[k]=v end
  for i,v in ipairs(fixed.dtHistory or {}) do out["dt"..i]=v end
  return out
end
local function equal(a,b)
  for k,v in pairs(a) do if b[k]~=v then return false,k end end
  for k in pairs(b) do if a[k]==nil then return false,k end end
  return true
end

for _,hz in ipairs({60,4194304/70224}) do
  for _,display in ipairs(displays) do
    local name,period,time=display[1],display[2],display[3]
    local times=frames(240,time)
    for _,speed in ipairs({1,2,4}) do
      local label=("%s, x%d, %.2f steps a second"):format(name,speed,hz)
      local fixed,Game4=process()
      fixed.setHz(hz)
      fixed.refreshPeriod=period
      local cold,total=heartgold(Game4,times,speed)

      -- The rules are still those of the shared clock. Game4 caps a frame at
      -- 0.1 s before it gets there.
      fixed=process()
      fixed.setHz(hz)
      fixed.refreshPeriod=period
      local capped={}
      for i,dt in ipairs(times) do capped[i]=math.min(dt,0.1) end
      T.check(same(cold,other(fixed,capped,speed)),"a cold start follows FixedStep: "..label)
      if not name:find("stalls") then
        local want=0
        for _,dt in ipairs(times) do want=want+dt*hz*speed end
        -- Two uneven frames in a row can go over the catch-up limit.
        T.check(math.abs(total-want)<=math.max(2*speed,want*0.02),
          ("%s: %d steps, not %.1f"):format(label,total,want))
      end

      for _,count in ipairs({0,1,2,3,4,5,600}) do
        for _,last in ipairs({"play","load","menu"}) do
          fixed,Game4=process()
          fixed.setHz(hz)
          fixed.refreshPeriod=period
          other(fixed,frames(count,time),count%2==0 and 4 or 1,last)
          local before=state(fixed)
          local warm,_,game=heartgold(Game4,times,speed)
          local ok,at=same(cold,warm)
          T.check(ok,("after %d frames ending in %s, frame %s differs: %s"):format(count,last,tostring(at),label))
          local kept,key=equal(before,state(fixed))
          T.check(kept,("HeartGold changed the other game's %s: %s"):format(tostring(key),label))
          T.check(rawget(game.clock,"accum")~=nil and game.clock~=fixed,"HeartGold has a clock of its own")
        end
      end
    end
  end
end

-- Back and forth in one process, with a different display and speed each time.
do
  local fixed,Game4=process()
  for turn=1,24 do
    local a,b=displays[turn%#displays+1],displays[(turn*5)%#displays+1]
    local speed=turn%3+1
    local cleanFixed,cleanGame=process()
    cleanFixed.refreshPeriod=a[2]
    local otherAlone=other(cleanFixed,frames(turn,a[3]),speed)
    cleanFixed,cleanGame=process()
    cleanFixed.refreshPeriod=b[2]
    local alone=heartgold(cleanGame,frames(120,b[3]),speed)

    fixed.refreshPeriod=a[2]
    T.check(same(otherAlone,other(fixed,frames(turn,a[3]),speed)),"the other game is on time, turn "..turn)
    fixed.refreshPeriod=b[2]
    T.check(same(alone,(heartgold(Game4,frames(120,b[3]),speed))),"HeartGold is on time, turn "..turn)
  end
end

-- Settings are shared and can change while HeartGold runs. Session state isn't,
-- and that includes any that FixedStep gains later.
do
  local fixed,Game4=process()
  other(fixed,frames(9,every(1/60)),4)
  fixed.phasedFor,fixed.somethingNew=1/144,{}
  local clock=Game4.new().clock
  for _,key in ipairs({"dtHistory","phasedFor","maxAccum","somethingNew"}) do
    T.check(clock[key]==nil,"a new clock has no "..key)
  end
  T.check(clock.callback~=fixed.callback and clock.accum==0 and clock.dtSum==0
    and clock.suppressCatchup==false and clock.frameBreak==false,"a new clock starts empty")
  fixed.refreshPeriod=1/120
  fixed.setHz(4194304/70224)
  T.check(clock.refreshPeriod==1/120 and clock.STEP==fixed.STEP,"display and speed settings stay shared")
  fixed.refreshPeriod=nil
  T.check(clock.refreshPeriod==nil,"and can be cleared")
end

T.finish()
