-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/rankings_test.lua
-- The weekly rankings at the Global Terminal: the player's team, what a client
-- sends and takes, and answers that are none.
local T=require("tests.harness").suite("Trainer rankings")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=require("tests.love_stub")
local Avatar=require("src.core.game4.field.Avatar")
local Rankings=require("src.online.global.Rankings")
local Server=require("tests.gen4.support.rankings")
local Terminal=require("src.online.global.Terminal")
local eq,check=T.eq,T.check
local dialogue=require("src.core.game4.Dialogue").new(cart)

for id=0,7 do
  for _,sprite in ipairs({0,97}) do
    local p={trainerId=id,sprite=sprite}
    local first=Avatar.type(p)
    check(first>=(sprite==97 and 8 or 0) and first<=(sprite==97 and 15 or 7),"a type of its own gender")
    p.avatarClass=Avatar.classes[Avatar.choice(p,2)]
    eq(Avatar.type(p),Avatar.choice(p,2)-1,"the chosen one")
  end
end
for i,class in ipairs(Avatar.classes) do
  local function plain(text) return (text:gsub("{.-}",""):gsub("[^%a]",""):upper()) end
  eq(plain(dialogue:message(13,315+i,nil,true)),plain(dialogue:message(730,class,nil,true)),"type "..i.." has the name of its class")
end

local function run(fn,...)
  local args={...}
  local co=coroutine.create(function() return fn(unpack(args)) end)
  local ok,a,b
  repeat
    ok,a,b=coroutine.resume(co)
    if not ok then check(false,tostring(a)) return end
  until coroutine.status(co)=="dead"
  return a,b
end

local server=Server.new()
server.wait=2
local p={name="ME"}
local terminal=Terminal.new({version="heartgold",transport=server.transport,save=function() return p end,
  write=function() return true end,name=function() return "ME" end,gender=function() return 0 end})
local client=Rankings.new(terminal,{cart=cart,player=p,dialogue=dialogue,battle={data={personal=function() return {forms=1} end}}})
local function view() return run(client.view,client,{type=3,species=25},{["29"]=5}) end

local all=view()
local sent=server.bodies[#server.bodies]
T.same({sent.type,sent.species,sent.stats},{3,25,{["29"]=5}},"the team and the counts go")
eq(sent.name,nil,"no name with them")
eq(#all.current,3,"three rankings this week")
eq(#all.last,3,"and of last week")
eq(all.current[1].types[1].id,8,"in the order of the server")
check(all.current[1].types[1].score~=all.current[1].types[2].score,"a place each")
eq(all.last[2].types[2].score,40,"last week with scores")

local whole=server.answer
local function bad(label,bend,which)
  local answer=require("src.link.Json").decode(require("src.link.Json").encode(whole))
  bend(answer)
  server.answer=answer
  local got=view()
  eq(got and #got[which or "last"],0,label.." isn't taken")
  eq(got and #got[which=="current" and "last" or "current"],3,"the other week is")
end
bad("two rankings",function(a) a.last[3]=nil end)
bad("no such record",function(a) a.last[1].record=81 end)
bad("half a record",function(a) a.last[1].record=1.5 end)
bad("no such type",function(a) a.last[1].types[1].id=16 end)
bad("a type twice",function(a) a.last[1].types[2].id=a.last[1].types[1].id end)
bad("no such species",function(a) a.last[1].species[1].id=494 end)
bad("no species",function(a) a.last[1].species=nil end)
bad("nobody",function(a) a.last[1].types={} end)
bad("a score below nothing",function(a) a.last[2].types[4].score=-1 end)
bad("scores out of order",function(a) a.last[2].types[4].score=100 end)
bad("a word for a score",function(a) a.last[1].types[1].score="9" end)
bad("too many species",function(a) for i=1,21 do a.current[1].species[i]=i end end,"current")
bad("a word for a team",function(a) a.current[1].types[1]="A" end,"current")
bad("nothing at all",function(a) a.current=nil end,"current")
server.answer,server.code={error="other_generation"},409
eq(select(2,view()),"other_generation","the server's reason")
server.code,server.answer=nil,whole
server.away=true
local got,why=view()
check(got==nil and why,"no line, no rankings")
T.finish()
