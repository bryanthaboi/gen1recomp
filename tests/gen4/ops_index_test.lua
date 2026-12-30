-- Field commands: every one that can be read has something to do, or is known
-- to do nothing. With a cartridge, also the shared scripts and Events:ahead.
local T=require("tests.harness").suite("HeartGold field commands")
local Index=require("src.core.game4.field.ops.Index")
local Ops=require("src.core.game4.field.Opcodes")
local Commands=require("src.core.game4.field.Commands")
local Script=require("src.core.game4.field.Script")
local Events=require("src.core.game4.field.Events")
local Banks=require("src.core.game4.field.Banks")

-- The files and what they hold.
T.eq(#Index.modules,46,"planned files")
local listed={}
for _,name in ipairs(Index.modules) do
  T.check(not listed[name],"listed once: "..name)
  listed[name]=true
  T.check(type(require("src.core.game4.field.ops."..name).ops)=="table","file "..name)
end
local function fake(text) return {ops={[240]={text,"h",run=function() end}}} end
local ok,why=pcall(Index.collect,{Lift=fake("a"),Common=fake("b")})
T.check(not ok and why:find("240") and why:find("Lift") and why:find("Common"),"two files can't have one command")
T.check(not pcall(Index.collect,{Lift={ops={[240]={"SetDynamicWarp","h"}}}}),"a command needs something to do")
for op,entry in pairs(Index.ops) do
  T.check(not Index.nothing[op],op.." does something")
  if Ops[op] and not entry.read and not Ops[op].read then
    T.eq(entry[2],Ops[op][2],"widths of "..op)
  end
end
for op in pairs(Index.nothing) do T.check(Ops[op],"length of "..op) end

-- Runs one script made of the given halfwords, followed by End.
local bank=300
local function script(words,index)
  local s={}
  for i,n in ipairs({4*index,0,unpack(words)}) do s[i]=string.char(n%256,math.floor(n/256)) end
  return table.concat(s).."\2\0"
end
local function start(data,p)
  local map=61
  p=p or {map=map,x=1,z=1,dir="up",flags={},vars={},party={},starter=155,trainers={}}
  Banks[map]={bank,0,0,0}
  local game={player=p,follower={x=1,z=2},world={object=function() end},
    cart={member=function(_,path,id)
      assert(path=="a/0/1/2" and id==bank,"no file")
      return data
    end}}
  return Script.new(game,{id=0,dir="up",trainer=1}),p
end
local before=Banks[61]

-- What becomes of a command: Script.lua or Commands.lua takes it ("run"), or
-- Commands.lua says that it has no effect. An error means that it was taken,
-- since there is no real game around it. Some look at an argument first.
local function reaches(op)
  local run,answer=Commands.run
  function Commands.run(s,number,...)
    local result=run(s,number,...)
    if number==op then answer=result==false end
  end
  local taken=false
  for _,argument in ipairs({0,1,2}) do
    answer=nil
    local s=start(script({op,argument,argument,argument,argument,argument},0))
    pcall(coroutine.wrap(function() s:execute(1) end))
    taken=taken or not answer
  end
  Commands.run=run
  return taken
end
local unhandled={}
for op=0,852 do
  if Ops[op] or Index.ops[op] then
    local taken=reaches(op)
    T.eq(taken,not (Index.nothing[op] or Index.waiting[op]) or Index.ops[op]~=nil,
      "what happens to "..op)
    if not taken and not Index.nothing[op] then unhandled[#unhandled+1]=op.." "..Ops[op][1] end
  end
end
print("Read without effect so far: "..table.concat(unhandled,", "))

-- A command from a file: its arguments, its message bank, waiting, the varying
-- length, and that it comes before Commands.lua.
do
  local got={}
  Index.ops[600]={"Test","bhw",run=function(s,...) got={s.bank,...};got.answer=coroutine.yield("wait",5) end}
  Index.ops[601]={"Vary",read=function(r)
    local n=r.b()
    if n==2 then return n,r.w() end
    return n
  end,run=function(_,...) got.vary=got.vary or {};table.insert(got.vary,{...}) end}
  local s=start("\4\0\0\0\2\0".."\88\2\7\1\2\255\255\255\255".."\89\2\2\3\0\0\0".."\89\2\1".."\2\0")
  Banks[61]={bank,0,44,0}
  local step=coroutine.wrap(function() s:execute(2);return "done" end)
  -- The table has one entry, so script 2 would start in the middle of it.
  T.check(not pcall(step),"a script past the table")
  s=start("\0\0\0\0".."\88\2\7\1\2\255\255\255\255".."\89\2\2\3\0\0\0".."\89\2\1".."\2\0")
  Banks[61]={bank,0,44,0}
  step=coroutine.wrap(function() s:execute(1);return "done" end)
  T.same({step()},{"wait",5},"a command can wait")
  T.eq(step("answer"),"done","the script goes on")
  T.same({got[1],got[2],got[3],got[4],got.answer},{44,7,513,-1,"answer"},"arguments, message bank and answer")
  T.same(got.vary,{{2,3},{1}},"arguments of varying length")
  Index.ops[600],Index.ops[601]=nil,nil
end

-- What a script needs, over its branches and calls. 177 is Rock Climb.
do
  local _,p=start("")
  local function missing(...)
    local s=start(script({...},0),p)
    return Script.missing(s.cart,61,1)
  end
  local had=Index.ops[177]
  Index.ops[177]=nil
  T.same(missing(96),{},"nothing missing")
  T.same(missing(28,256,2,0,2,177,0),nil,"a script with a jump outside itself")
  T.same(missing(26,2,0,2,177,0),{177},"in a part that is called")
  T.same(missing(22,2,0,177,2),{},"not in a part that is jumped over")
  T.same(missing(400,2,0x280,0),{},"a command of varying length")
  Index.ops[177]={"RockClimb","h",run=function() end}
  T.same(missing(26,2,0,2,177,0),{},"once a file has it")
  Index.ops[177]=had
end
Banks[61]=before

-- Blackouts lead to the last Center, to the League's lobby, or home.
T.same({Events.blackoutSpawn(nil)},{63,5,7},"home")
T.same({Events.blackoutSpawn(6)},{185,8,13},"Goldenrod")
T.same({Events.blackoutSpawn(5)},{236,8,13},"Cianwood, not Ecruteak")
T.same({Events.blackoutSpawn(22)},{300,6,21},"Pokémon League")
for _,id in ipairs({1,10,13,21,26,27,31}) do T.eq(Events.blackoutSpawn(id),63,"no Center for "..id) end

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local save=require("tests.gen4.support.goldenrod_save")
local Tiles=require("src.core.game4.field.tiles.Index")
local Maps=require("src.core.game4.Maps")

-- Every Center of the table is one, with room to stand at its counter.
for id=1,30 do
  local map,x,z=Events.blackoutSpawn(id)
  if map~=63 then T.check(Maps.all[map] and Maps.all[map].indoors,"spawn "..id.." is a building") end
  if Maps[map] and map~=63 then
    T.check(require("src.core.game4.World").new(cart):canStand(map,x,z),"room at spawn "..id)
  end
end

-- One script from each group: the bank and the messages it belongs to.
do
  local seen
  local reader={member=function(_,path,id)
    if path=="a/0/1/2" then seen=id end
    return cart:member(path,id)
  end}
  for _,row in ipairs({{10490,263},{10450,264},{10440,2},{10401,151},{10351,952},{10300,734},{10201,144},
      {10150,955},{10100,954},{10000,146},{9950,148},{9900,136},{9850,167},{9800,166},{9700,163},{9600,149},
      {9500,265},{9300,143},{9200,164},{9100,0},{9000,4},{8900,165},{8800,262},{8000,145},{7254,141},
      {5000,953},{3000,953},{2800,150},{2500,1},{2003,3}}) do
    seen=nil
    -- Read only the start: a call to another script would change seen.
    local execute=coroutine.wrap(function()
      local s=Script.new({cart={member=function(_,...) reader:member(...);error("read") end},player=save(0,155)})
      s:execute(row[1])
    end)
    pcall(execute)
    T.eq(seen,row[2],"bank of script "..row[1])
  end
end

-- What is still missing for the shared scripts above 8800.
do
  local need={}
  for _,range in ipairs({{8800,8803},{8900,8900},{9000,9017},{9100,9101},{9200,9205},{9300,9300},{9500,9500},
      {9700,9700},{9800,9800},{9850,9852},{9900,9900},{9950,9950},{10000,10018},{10100,10100},{10150,10150},
      {10201,10203},{10300,10300},{10350,10361},{10400,10438},{10440,10440},{10450,10455},{10490,10490}}) do
    for id=range[1],range[2] do
      for _,op in ipairs(Script.missing(cart,61,id) or {}) do need[op]=need[op] or id end
    end
  end
  local list={}
  for op,id in pairs(need) do list[#list+1]=op.." ("..id..")" end
  table.sort(list,function(a,b) return tonumber(a:match("%d+"))<tonumber(b:match("%d+")) end)
  print("Unknown to shared scripts, with the first that needs each: "..table.concat(list,", "))
end
T.eq(Script.missing(cart,61,65535),nil,"65535 is no script")

-- People and tiles answer once every command of their script is there.
do
  local r=Run.new(cart,save(0,155))
  local ev,p=r.ev,r.p
  local nurse,desk,link=r.w:object(p.map,0),nil,nil
  T.eq(p.map,185,"in Goldenrod's Center")
  for _,o in ipairs(r.w:allObjects(185)) do
    if o.script==9017 then desk=o elseif o.script==9001 then link=o end
  end
  T.check(nurse and desk and link,"the Center's staff")
  T.check(ev:answers(9017) and ev:answers(2002) and not ev:answers(0) and not ev:answers(65535),"who answers")
  T.eq(ev:answers(9001),#Script.missing(cart,185,9001)==0,"the link desk waits for its commands")
  for _,id in ipairs({10003,10005,10016}) do
    T.eq(ev:answers(id),#Script.missing(cart,185,id)==0,"field move script "..id)
  end
  local action,had=Tiles.action,Index.ops[179]
  function Tiles.action(world,who) return world==r.w and who==p and 10005 or nil end
  p.dir="left"
  Index.ops[179]=nil
  ev.known=nil
  T.eq(ev:ahead(p),nil,"no Waterfall without its command")
  Index.ops[179]={"Waterfall","h",run=function() end}
  ev.known=nil
  T.same({ev:ahead(p)},{"script",10005},"a tile's script")
  Tiles.action,Index.ops[179]=action,had
  -- Each visit is announced after the entry script, with the way in.
  local enter,entered=Tiles.enter,nil
  function Tiles.enter(game,via) entered={game.player.map,via,game.events.data~=nil} end
  r.game:place(nil,"respawn")
  T.same(entered,{185,"respawn",true},"tiles hear of a visit")
  Tiles.enter=enter
end
T.finish()
