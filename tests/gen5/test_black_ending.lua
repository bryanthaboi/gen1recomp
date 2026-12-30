-- Isolate the ending caller and home event. The battle, playback and
-- storage boundaries have separate integration tests. Never open a save.
local path=os.getenv("BLACK_ROM")
if not path then print("Black ending skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black ending order")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Script=require("src.core.game5.script.Script")
local Scenes=require("src.core.game5.Scenes")
local Lifecycle=require("src.core.game5.Lifecycle")
local Credits=require("src.core.game5.Credits")
local field=require("src.core.game5.Field").new(cart)
local zone=field:zone("zone:278")
local original=cart:member("a/0/5/7",556)
local function offset(n)
  return string.char(n%256,math.floor(n/256)%256,0,0)
end
-- Prepared call frame. Keep the actual 232 battle, result check, 156
-- operands, return and 40b6 write. Exclude the preceding choreography.
local function fixture()
  local data=original:sub(1,60)..offset(0x1121-64)..original:sub(65)
  return data:sub(1,0x11a5)..string.char(0x1e,0)..offset(0x15fa-0x11ab)..data:sub(0x11ac)
end
local load,clear=Credits.load,Lifecycle.firstClear
local function check(failure)
  local mod={}
  local p={map="zone:278",x=15,y=12,stage=5,flags={},vars={[0x40b6]=5},modData=mod,
    postgame=false,credits=0}
  local g={cart=setmetatable({},{__index=cart}),field=field,player=p,time=0,battle={}}
  local events={}
  local function event(key) events[#events+1]=key end
  local resources={}
  function g.cart:member(archive,id)
    if id==556 then return fixture() end
    return cart:member(archive,id)
  end
  function g:fight(_,opts)
    T.eq(opts.trainerId,232,"final victory required")
    return "win"
  end
  function Credits.load()
    event("load")
    if failure=="load" then return nil,"missing test data" end
    return resources
  end
  function g:playCredits(part,res)
    T.eq(res,resources,"single resource set")
    event(part)
    if failure==part then return nil,"test playback error" end
    return true
  end
  function g.battle:heal() event("heal") end
  local attempts=0
  function Lifecycle.firstClear(game)
    T.check(game==g and p.map=="bedroom" and p.x==5 and p.y==6 and p.flags[0x960]
      and p.vars[0x40b6]==5 and p.modData==mod,"save after return and before continuation")
    event("write")
    attempts=attempts+1
    if attempts==1 then return false,"test" end
    p.credits,p.postgame=1,true
    return true
  end
  function g:ask() event("ask") return failure~="save" end
  local co=coroutine.create(function() return Script.run(g,zone,16) end)
  local ok,err,committed
  function g:resume()
    local status
    status,ok,err,committed=coroutine.resume(co)
    assert(status,ok)
  end
  g:resume()
  for _=1,3 do
    if coroutine.status(co)=="dead" then break end
    T.eq(g.mode,"creditWait","inter-part wait")
    Scenes.update(g,0,true)
    T.eq(coroutine.status(co),"suspended","input cannot skip")
    g.time=g.time+g.duration
    Scenes.update(g,1/60)
  end
  T.eq(coroutine.status(co),"dead",err or "bounded ending")
  T.eq(p.modData,mod,"adopted table preserved")
  if not failure then
    T.check(ok and p.vars[0x40b6]==6 and p.postgame,err or "continuation after End")
  elseif failure=="end" then
    T.check(committed and err:find("0x0156",1,true) and p.postgame and p.map=="bedroom"
      and p.vars[0x40b6]==5,"playback failure preserves committed state")
  else
    T.check(not ok and err and p.map=="zone:278" and not p.flags[0x960]
      and not p.postgame and p.vars[0x40b6]==5,err or "rollback before commit")
  end
  return table.concat(events,",")
end
local order="load,credits,demo,heal,write,ask"
T.eq(check("load"),"load","missing data before playback")
T.eq(check("demo"),"load,credits,demo","demo failure before write")
T.eq(check("save"),order,"cancel before commit")
T.eq(check("end"),order..",write,end","no duplicate event")
T.eq(check(),order..",write,end","retry only write")
Credits.load,Lifecycle.firstClear=load,clear
T.finish()
