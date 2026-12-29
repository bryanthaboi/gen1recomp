-- Record real Subway battles, reload them from the save and fight them
-- again. Nothing here writes outside the memory-only file system.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Battle Videos skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
require("tests.gen5._black_entry")
love.audio=nil
local T=require("tests.harness")
local Services=require("src.core.game5.Services")
local Recording=require("src.core.game5.battle.Recording")
local Recorder=require("src.core.game5.Recorder")
local Persistence=require("src.core.game5.Persistence")
local Inventory=require("src.core.game5.Inventory")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local p=require("src.core.game5.Profile").new()
local g={player=p,cart=cart,field=require("src.core.game5.Field").new(cart),
  battle=require("src.core.game5.Battle").new(cart),text=require("src.core.game5.Text").new(cart)}
p.name,p.stage,p.starter="Metro",5,498
for _,id in ipairs({500,642,245,243}) do p.party[#p.party+1]=g.battle:mon(id,65) end
Services.visit(g)
p.services.activities={points=0,best={},shows={}}

require("tests.gen5._black_scenes")(g)
function g:ask(line) self.asked[#self.asked+1]=line return self.answer~=false end
function g:say(line) self.lines[#self.lines+1]=line end
-- Vary the answers. Refused ones come back as another prompt.
local function settle(b)
  local n=0
  for _=1,40000 do
    if b.result then return b.result end
    if b.mode=="message" then b:press("start")
    else
      n=n+1
      b.cursor=b.mode=="commands" and (n%7==0 and 3 or 1) or n%b.count+1
      b:press(n%11==0 and "b" or "a")
    end
  end
  error("battle did not end")
end
function g:fight(kind,options)
  self.fights=(self.fights or 0)+1
  self.last=options
  assert(self.battle:begin(options.player or self.player,kind,options))
  if options.player then return self.watch(self.battle) end
  return settle(self.battle)
end
local function run(fn,choices)
  g.lines,g.asked={},{}
  local co=coroutine.create(fn)
  local ok,err=coroutine.resume(co)
  if ok and g.service and g.service.rows[1]==g.text:get(9,47,true) then ok,err=coroutine.resume(co,1) end
  for _,choice in ipairs(choices) do
    assert(ok,err)
    assert(g.service and (choice==0 or g.service.rows[choice]),g.lines[#g.lines] or "missing choice")
    g.rows,g.title=g.service.rows,g.service.title
    ok,err=coroutine.resume(co,choice~=0 and choice or nil)
  end
  assert(ok,err)
  return co
end
local function reload()
  p=assert(Persistence.read(g))
  g.player=p
end
local function board(id,choices)
  p.map,p.x,p.y,p.dir="zone:"..id,12,16,"up"
  return run(function() return Services.interact(g,"actor",12,15) end,choices)
end

-- Every format fights the same battle again from its seed and answers.
local captured
for _,case in ipairs({{67,{1,2,3}},{69,{1,2,3,4}},{71,{1,2,3}}}) do
  for round=1,3 do
    p.services.activities.run=nil
    g.lastBattle=nil
    board(case[1],case[2])
    local tape=g.last.tape
    local video=assert(tape.done,"finished battle recorded")
    T.check(#video.log==tape.at and #video.log>0,"answers of "..case[1])
    T.check(Recording.valid(video,g.battle),"valid video")
    T.check(Recording.check(g.battle.data,video),"same battle again, line "..case[1].." round "..round)
    captured=video
  end
end
T.check(captured.partner and captured.second,"all four Multi trainers kept")

local changed={}
for k,v in pairs(captured) do changed[k]=v end
changed.seed=changed.seed%2147483646+1
T.check(not Recording.check(g.battle.data,changed),"another seed is refused")
changed.seed=captured.seed
changed.log=captured.log:sub(1,-2)
T.check(not Recording.check(g.battle.data,changed),"missing answer is refused")
changed.log=captured.log
changed.version=Recording.version+1
T.check(Recording.valid(changed) and not Recording.check(g.battle.data,changed),"another version stays but will not play")

-- The ordinary generator is only borrowed while a recorded script runs.
local calls,random=0,math.random
math.random=function(...) calls=calls+1 return random(...) end
T.check(Recording.check(g.battle.data,captured),"replay under a watched generator")
math.random=random
T.eq(calls,0,"a replay draws nothing from the shared generator")

-- Between two cars: Record appears with the item, asks before replacing.
local state=p.services.activities
state.video=nil
local fought=g.fight
function g:fight(kind,options)
  local result=fought(self,kind,options)
  if options.player then return result end
  options.tape.done=captured
  return "win"
end
T.eq(Inventory.count(p,465),0,"no recorder yet")
state.run=nil
board(67,{1,2,3,2})
T.eq(#g.rows,3,"no Record without the Vs. Recorder")
assert(Inventory.add(p,465))
state.run=nil
board(67,{1,2,3,2,2})
T.check(state.video==captured and state.run and state.run.wins==1,"recorded, then rested")
T.eq(#g.rows,3,"Record leaves the menu once used")
reload()
state=p.services.activities
T.same(state.video,captured,"video survives a reload")
local ask=g.ask
g.answer=false
function g:ask(line)
  if line:find("good to see you back") then return true end
  return ask(self,line)
end
board(67,{2,3})
T.same(state.video,captured,"declined overwrite keeps the video")
g.ask,g.answer=ask,nil

-- Watch it from the Bag. The trainer and the save stay as they were.
local before=require("src.core.SaveSerializer").encode(p)
local steps,co
g.watch=function(b)
  steps=0
  while not b.result do
    steps=steps+1
    assert(steps<200000,"playback never ends")
    if b.mode~="message" then b:press("a") b:press("down") end
    b:update(1/4)
  end
  T.eq(b.tape.sum,captured.sum,"playback matches the recording")
  return b.result
end
g.fights=0
run(function() require("src.core.game5.Apps").open(g,2,function() end) end,{})
T.check(g.mode=="bag" and Inventory.usable(cart,465),"Vs. Recorder offers Use")
g.lines={}
co=coroutine.create(function() require("src.core.game5.Apps").open(g,2,function() end) end)
coroutine.resume(co)
coroutine.resume(co,465)
T.check(g.service and g.service.rows[1]:find("Metro",1,true),"opened from the Bag")
run(function() Recorder.open(g) end,{1,1,0,0})
T.eq(g.fights,1,"video played")
T.eq(g.battle.result,captured.result,"same result on screen")
T.eq(require("src.core.SaveSerializer").encode(p),before,"watching changes nothing")
g.watch=function(b)
  for _=1,30 do b:update(1/4) end
  b:press("b")
  T.eq(b.result,"stop","quit during playback")
  return b.result
end
run(function() Recorder.open(g) end,{1,1,2,0,0,0})
T.eq(#g.lines,0,"quitting is not an error")
T.check(Services.valid(p,g.battle),"video accepted in the save")
state.video.log="9"
T.check(not Services.valid(p,g.battle),"damaged answers refused")
reload()
state=p.services.activities
run(function() Recorder.open(g) end,{1,3,0})
T.check(g.rows[1]:find("EMPTY"),"empty after deleting")
reload()
T.eq(p.services.activities.video,nil,"deletion saved")
T.finish("Black Battle Videos")
