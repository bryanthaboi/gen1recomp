-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/shared_photos_test.lua
-- Dress-Up photos, PC Boxes and Musical Photos of the Global Terminal: what a
-- client sends and takes, and answers that are none.
local T=require("tests.harness").suite("Shared photos and Boxes")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=require("tests.love_stub")
local Photos=require("src.online.global.Photos")
local Server=require("tests.gen4.support.photos")
local Terminal=require("src.online.global.Terminal")
local eq,check=T.eq,T.check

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
local game={cart=cart,player=p,dialogue=require("src.core.game4.Dialogue").new(cart),
  battle={data={personal=function() return {forms=2} end}}}
local function board(what,gen)
  return Photos.new(Terminal.new({version=gen==5 and "black" or "heartgold",transport=server.transport,save=function() return p end,
    write=function() return true end,name=function() return "ME" end,gender=function() return 0 end}),gen or 4,game,what)
end
local function dressed()
  return {species=25,form=0,gender=1,shiny=true,x=90,y=100,backdrop=3,word=40,rank=1,items={{id=4,x=1,y=2},{id=99,x=-20,y=170}}}
end
local function boxed()
  return {category=2,wallpaper=23,name="FRIENDS",mons={{slot=1,species=25,form=0,gender=0},{slot=30,species=490,form=0,egg=true}}}
end
local function staged()
  local cast={}
  for i=1,4 do cast[i]={id=494+i,form=0,gender=i%2,top=i==1,worn={{slot=0,id=i},{slot=8,id=99}}} end
  return {show=2,year=2011,month=12,day=31,cast=cast}
end

local all={dressup={dressed,"photo",{species=25}},boxes={boxed,"box",{category=2}},musicals={staged,"photo",{species=495},5}}
for name,one in pairs(all) do
  local make,holds,query,gen=unpack(one,1,4)
  local remote=board(name,gen)
  local extra=make()
  extra.pid,extra.otId,extra.trainer,extra.note=1,2,"ME","hello"
  for _,mon in ipairs(extra.mons or extra.cast or {}) do mon.pid,mon.metPlace,mon.nickname=5,7,"X" end
  check(run(remote.send,remote,extra),name.." is sent")
  T.same(server.bodies[#server.bodies].data[holds],make(),name.." goes with nothing else")
  eq(select(2,run(remote.send,remote,make())),"same",name.." goes only once")
  local rows=run(remote.list,remote,query)
  eq(#rows,1,name.." is in the list")
  T.same(rows[1][holds],make(),name.." comes as it went")
  eq(rows[1].name,"ME","with its name")
  eq(select(2,run(remote.send,remote,{})),"corrupted",name.." of nothing stays here")
end
eq(#run(board("dressup").list,board("dressup"),{species=26}),0,"none of another species")

local function each(name,label,bend)
  local make,holds,query,gen=unpack(all[name],1,4)
  server.bend=function(post) bend(post.head[holds],post) end
  local remote=board(name,gen)
  eq(#(run(remote.list,remote,query) or {1}),0,name.." with "..label.." isn't taken")
  server.bend=nil
end
for label,bend in pairs({
  ["no name"]=function(_,post) post.trainer.name=nil end,
  ["a name with a command"]=function(_,post) post.trainer.name="{COLOR 1}" end,
  ["a long name"]=function(_,post) post.trainer.name=("A"):rep(99) end,
  ["no content"]=function(_,post) post.head={} end,
  ["text for content"]=function(_,post) post.head="x" end,
}) do for name in pairs(all) do each(name,label,bend) end end
for label,bend in pairs({
  ["a species there isn't"]=function(o) o.species=9999 end,
  ["a species of Black"]=function(o) o.species=500 end,
  ["a form there isn't"]=function(o) o.form=9 end,
  ["another backdrop"]=function(o) o.backdrop=18 end,
  ["a place far away"]=function(o) o.x=1e6 end,
  ["half a place"]=function(o) o.y=1.5 end,
  ["another accessory"]=function(o) o.items[1].id=100 end,
  ["eleven accessories"]=function(o) for i=1,11 do o.items[i]={id=1,x=1,y=1} end end,
  ["a rank behind all"]=function(o) o.rank=3 end,
  ["a word of text"]=function(o) o.word="hello" end,
}) do each("dressup",label,bend) end
for label,bend in pairs({
  ["another category"]=function(o) o.category=6 end,
  ["another wallpaper"]=function(o) o.wallpaper=24 end,
  ["a name with a command"]=function(o) o.name="{STRVAR}" end,
  ["nobody"]=function(o) o.mons={} end,
  ["two in one place"]=function(o) o.mons[2].slot=1 end,
  ["a place 31"]=function(o) o.mons[1].slot=31 end,
  ["a Pokemon there isn't"]=function(o) o.mons[1].species=0 end,
}) do each("boxes",label,bend) end
for label,bend in pairs({
  ["another show"]=function(o) o.show=5 end,
  ["a month 13"]=function(o) o.month=13 end,
  ["three of them"]=function(o) o.cast[4]=nil end,
  ["a species there isn't"]=function(o) o.cast[1].id=650 end,
  ["another prop"]=function(o) o.cast[1].worn[1].id=100 end,
  ["two props in one place"]=function(o) o.cast[1].worn[2].slot=0 end,
  ["no top"]=function(o) o.cast[1].top=nil end,
}) do each("musicals",label,bend) end

server.away=true
eq(select(2,run(board("boxes").list,board("boxes"),{category=2})),"offline","without a server")
T.finish()
