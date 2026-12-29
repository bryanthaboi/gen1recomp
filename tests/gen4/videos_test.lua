-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/videos_test.lua
-- Battle Videos of the Global Terminal: what a client sends and takes, answers
-- that are no videos, and what the save keeps of others.
local T=require("tests.harness").suite("HeartGold shared Battle Videos")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=require("tests.love_stub")
local Encoder=require("src.core.SaveData")
local Recording=require("src.core.game4.battle.Recording")
local Pad=require("src.core.game4.recorder.Pad")
local Save=require("src.core.game4.recorder.Save")
local Server=require("tests.gen4.support.videos")
local Terminal=require("src.online.global.Terminal")
local Video=require("tests.gen4.support.video")
local Videos=require("src.online.global.Videos")
local eq,check=T.eq,T.check
local function copy(value) return Encoder.decode(Encoder.encode({v=value})).v end

local function run(fn,...)
  local args={...}
  local co=coroutine.create(function() return fn(unpack(args)) end)
  local ok,a,b,c
  repeat
    ok,a,b,c=coroutine.resume(co)
    if not ok then check(false,tostring(a)) return end
  until coroutine.status(co)=="dead"
  return a,b,c
end

local server=Server.new(Recording.cast)
local p={name="ME",sprite=0}
local game={cart=cart,player=p,dialogue=require("src.core.game4.Dialogue").new(cart)}
local videos=Videos.new(Terminal.new({version="heartgold",transport=server.transport,save=function() return p end,
  write=function() return true end,name=function() return "ME" end,gender=function() return 0 end}),4,game)
local mine=Video.fight(cart,4)
mine.type,mine.streak=15,7
mine.party[1].ot,mine.party[1].nickname="SOMEONE","EMBER"

-- ------- there and back
local number=run(videos.send,videos,mine,{favourite={species=250,form=0},greeting={bank=4,number=0,words={65535,65535}}})
check(type(number)=="string" and #number==12,"a video gets a number")
eq(mine.party[1].ot,"SOMEONE","the player's own is left as it was")
local sent=server.posts[1].video
check(sent.party[1].ot==nil and sent.friendName==nil and sent.rivalName==nil,"nothing about people is sent along")
local again,why,had=run(videos.send,videos,mine)
eq(again,nil,"it goes only once") eq(why,"same","and says so") eq(had,number,"with the number it has")
local row=run(videos.get,videos,number)
check(row and Recording.check(cart,row.video),"it comes back and plays")
eq(row and row.profile and row.profile.favourite.species,250,"with the profile")
eq(#run(videos.list,videos,{}),1,"it is in the list")
eq(#run(videos.list,videos,{species=493}),0,"and not where it doesn't belong")
local none,gone=run(videos.get,videos,"049999999999")
check(not none and gone=="gone","a number nobody has")
for _,bad in ipairs({"","4","04000000000a",false}) do
  local _,no=run(videos.get,videos,bad)
  eq(no,"gone","no number: "..tostring(bad))
end
local broken=copy(mine) broken.seed=(broken.seed or 0)+1 broken.commands={}
local _,refused=run(videos.send,videos,broken)
eq(refused,"corrupted","a video that goes another way isn't sent")
server.away=true
local _,off=run(videos.list,videos,{}) eq(off,"offline","without a server")
server.away=false

-- ------- answers that aren't to be trusted
local function each(label,bend,whole)
  server.bend=bend
  local list=run(videos.list,videos,{})
  if not whole then eq(list and #list,0,label.." isn't in a list") end
  local got,no=run(videos.get,videos,number)
  eq(got,nil,label.." isn't taken")
  eq(no,"corrupted",label.." says so")
  server.bend=nil
end
local function deep(change) return function(out)
  local fresh=copy({head=out.head,data=out.data})
  out.head,out.data=fresh.head,fresh.data
  change(out)
end end
for label,change in pairs({
  ["no head"]=function(o) o.head=nil end,
  ["a head of text"]=function(o) o.head="head" end,
  ["no number"]=function(o) o.number="12" end,
  ["a number of code"]=function(o) o.number="04{STRVAR1}"  end,
  ["no name"]=function(o) o.head.name="" end,
  ["a long name"]=function(o) o.head.name=("A"):rep(500) end,
  ["a name with a command"]=function(o) o.head.name="{COLOR 1}" end,
  ["a name with a line"]=function(o) o.head.name="A\nB" end,
  ["a kind there isn't"]=function(o) o.head.type=99 end,
  ["a streak of a half"]=function(o) o.head.streak=1.5 end,
  ["another sprite"]=function(o) o.head.sprite=5000 end,
  ["one side"]=function(o) o.head.cast[2]=nil end,
  ["an empty side"]=function(o) o.head.cast[1]={} end,
  ["seven of a side"]=function(o) for i=1,7 do o.head.cast[1][i]={species=1,form=0} end end,
  ["a species there isn't"]=function(o) o.head.cast[1][1].species=9999 end,
  ["a form there isn't"]=function(o) o.head.cast[1][1]={species=1,form=9} end,
}) do each(label,deep(change)) end
for label,change in pairs({
  ["no video"]=function(o) o.data=nil end,
  ["a video of text"]=function(o) o.data.video="video" end,
  ["another backdrop"]=function(o) o.data.video.backdrop=500 end,
  ["no party"]=function(o) o.data.video.party=nil end,
  ["a level of 200"]=function(o) o.data.video.party[1].level=200 end,
  ["a Pokemon there isn't"]=function(o) o.data.video.party[1].species=600 end,
  ["a Trainer with a name of its own"]=function(o) o.data.video.trainer.name="{STRVAR}" end,
  ["words of a Trainer"]=function(o) o.data.video.trainer.loses="visit my page" end,
  ["a nickname with a command"]=function(o) o.data.video.party[1].nickname="{PAUSE 200}" end,
  ["another status"]=function(o) o.data.video.party[1].status="gone" end,
}) do each(label,deep(function(o) if o.data then change(o) end end),true) end
server.bend=deep(function(o) o.head.profile={favourite={species=9999,form=0},greeting={bank=9,number=1e9,words={"x"}}} end)
row=run(videos.list,videos,{})[1]
check(row and row.profile and not row.profile.favourite and not row.profile.greeting,"what is wrong in a profile is left out")
server.bend=nil
do
  local begin=server.transport.begin
  local first=true
  server.transport.begin=function(self,request)
    if first and request.url:find("videos/list") then first=false return {status="ok",code=401,body='{"error":"no_player"}'} end
    return begin(self,request)
  end
  eq(#(run(videos.list,videos,{}) or {}),1,"a forgotten player gets a new one")
  server.transport.begin=begin
end

-- ------- in the save
row=run(videos.get,videos,number)
local own={name="ME",sprite=0}
check(Save.put(own,2,row,function() return true end),"it goes into a place")
check(Save.valid(copy(own).recorder) and Save.has(copy(own),number),"and is there after Continue")
check(Recording.check(cart,Save.subject(copy(own),2).video),"and plays")
check(not Save.put(own,2,{name="X",number="1",video=row.video,sprite=0},function() return true end),"not without its number")
check(not Save.put(own,3,row,function() return false end) and not Save.subject(own,3),"a save that fails leaves the place empty")
Save.delete(own,2)
check(not Save.subject(own,2),"and it can be deleted")
for _,bad in ipairs({{["4"]={}},{["1"]={name="A"}},{["1"]="x"},"x"}) do
  check(not Save.valid({scheme=0,others=bad}),"a save with something else there is refused")
end

-- ------- the number
local x,dashes=Pad.layout(1)
eq(#x,12,"twelve digits") eq(#dashes,2,"in three groups")
for at=1,13 do
  local row_=Pad.layout(at)
  for i=2,12 do check(row_[i]>row_[i-1],"digit "..i.." is right of the one before, at "..at) end
end
T.finish()
