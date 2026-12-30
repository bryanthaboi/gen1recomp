-- BLACK_ROM=/path/to/your.nds luajit tests/gen5/test_black_global_videos.lua
-- Battle Videos at the Global Terminal in Black: sending, the lists, searching,
-- a number, saving, and answers that are no videos.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path or path=="" then print("Set BLACK_ROM to check Battle Videos") T.finish("Black shared Battle Videos") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Commands=require("src.core.game5.script.Commands")
local Encoder=require("src.core.SaveSerializer")
local Link=require("src.core.game5.global.Link")
local Pad=require("src.core.game5.global.Pad")
local Profile=require("src.core.game5.Profile")
local Recorder=require("src.core.game5.Recorder")
local Recording=require("src.core.game5.battle.Recording")
local Lifecycle=require("src.core.game5.Lifecycle")
local Stage=require("tests.gen5._black_videos")
local p=Profile.new()
p.name,p.stage,p.starter,p.map="Hilbert",65,495,"zone:41"
local g={player=p,cart=cart,field=require("src.core.game5.Field").new(cart),battle=require("src.core.game5.Battle").new(cart),
  text=require("src.core.game5.Text").new(cart)}
require("tests.gen5._black_scenes")(g)
p.party={g.battle:mon(495,20),g.battle:mon(16,20)}
p.party[2].pid,p.party[2].shiny,p.party[2].metLocation,p.party[2].metLevel=4294967295,true,60001,20
for id=1,649 do p.seen[tostring(id)]=true end
local writes,broken=0,false
Lifecycle.write=function()
  if broken then return false end
  writes=writes+1
  T.check(Profile.valid(p,g.field,g.battle),"what is written can be read again")
  return true
end
local videos={Stage.make(g,1,67,3,"KAZ"),Stage.make(g,2,69,8,"Zoé"),Stage.make(g,3,71,2,"RIN")}
for _,video in ipairs(videos) do T.check(Recording.check(g.battle.data,video),"it goes the same way, line "..video.platform) end
local server=require("tests.gen4.support.videos").new(Stage.cast,"05")
Link.transport=server.transport
server.wait=3
local numbers={}
for i,video in ipairs(videos) do numbers[i]=server.put(Encoder.decode(Encoder.encode(video)),video.name) end

local lines,played={},0
function g:say(text) lines[#lines+1]=text end
function g:ask(text) lines[#lines+1]=text return self.answer~=false end
function g:fight(_,options)
  played=played+1
  T.eq(options.tape.playing~=nil,true,"it plays from its tape")
  return "win"
end
function g:resume(value)
  local ok,err=coroutine.resume(self.script,value)
  assert(ok,err and debug.traceback(self.script,err))
end
-- Goes through the lists by what the rows say; digits for the number.
local function go(fn,...)
  lines={}
  g.script=coroutine.create(fn)
  g:resume()
  local choices={...}
  choices[#choices+1]="end"
  for _,choice in ipairs(choices) do
    for _=1,200 do
      if g.service and g.service.job then g.service.screen.update(g) else break end
    end
    if choice=="end" then break end
    local s=assert(g.service,"nothing to choose for "..tostring(choice).." after "..tostring(lines[#lines]))
    g.rows,g.title=s.rows,s.title
    if s.digits then
      if choice==false then Pad.press(g,"b")
      else
        for i=1,#choice do Pad.tap(g,8+48*(tonumber(choice:sub(i,i))%5)+4,72+32*math.floor(tonumber(choice:sub(i,i))/5)+4) end
        T.eq(s.digits,choice,"the digits by touch")
        Pad.press(g,"a")
      end
    elseif choice==false then g:resume()
    else
      local pick
      for i,row in ipairs(s.rows) do if (row==choice or choice~="SEARCH" and row:find(choice,1,true)) and not pick then pick=i end end
      g:resume(assert(pick,choice.." isn't one of "..table.concat(s.rows,", ")))
    end
  end
  if g.service and g.service.rows then g.rows,g.title=g.service.rows,g.service.title end
end
local function desk(kind)
  return function()
    local at=0
    local s={g=g,member=870,limit={left=1},word=function() at=at+1 return kind end}
    function s:value() return self:word() end
    function s:write() end
    Commands[0x165](s)
    T.eq(at,1,"0x165 takes its operand")
    lines[#lines+1]="done"
  end
end
local function said(words)
  for _,line in ipairs(lines) do if line:gsub("\n"," "):find(words,1,true) then return true end end
  return false
end

go(desk(0),"NEWEST","KAZ","VIEW PROFILE")
T.eq(#g.rows,5,"the profile: the train, the number and a team of three")
T.check(g.rows[1]:find("SINGLE TRAIN",1,true) and g.rows[2]:find("05-0",1,true),"with the number")
go(desk(0),"NEWEST","RIN","VIEW PROFILE")
T.eq(#g.rows,6,"two teams of a Multi Train")
go(desk(0),"NEWEST","Zoé","VIEW BATTLE VIDEO",false,false,"QUIT")
T.eq(played,1,"one is played") T.check(said("done"),"and the script goes on")
go(desk(0),"RANKING") T.eq(#g.rows,3,"the ranking has all of them")
T.check(server.bodies[#server.bodies].top==true,"and asks for the most watched")
go(desk(0),"SEARCH") T.eq(#g.rows,4,"two conditions")
go(desk(0),"SEARCH","OK!") T.check(said("any search criteria"),"one is needed")
go(desk(0),"SEARCH","FACILITY","Double","OK!")
T.check(#g.rows==1 and g.rows[1]:find("Zoé",1,true),"by the train")
go(desk(0),"SEARCH","FACILITY","Single","OK!") T.eq(#g.rows,1,"by another")
go(desk(0),"SEARCH","MON","STU",false,false,"QUIT","QUIT") T.check(said("done"),"out of every list")
do
  local one=videos[1].party[1].id
  local name=g.text:get(70,one)
  local group=("ABCDEFGHIJKLMNOPQRSTUVWXYZ"):sub(3*math.floor((name:byte()-65)/3)+1):sub(1,3)
  go(desk(0),"SEARCH","MON",group,name,"OK!")
  T.eq(server.bodies[#server.bodies].species,one,"by a Pokémon")
  T.check(#g.rows>=1,"which somebody has")
end
go(desk(0),"SEARCH BY RANKING",false,"QUIT") T.check(said("done"),"out again")

go(desk(0),"SEND")
T.check(said("There is no Battle Video to send"),"nothing to send")
require("src.core.game5.activities.MusicalRecords").state(p).video=Stage.make(g,8,67,12)
go(desk(0),"SEND")
T.check(said("Your Battle Video was sent") and said("05-00012-34570"),"it is sent and has a number")
T.check(server.posts[1].video.party[1].otName==nil,"without the names of people")
go(desk(0),"SEND")
T.check(said("can't be sent again"),"only once")
g.answer=false
local before=#server.asked
go(desk(0),"SEND") T.eq(#server.asked,before+1,"NO sends nothing")
g.answer=nil

go(desk(0),"BY NO",numbers[1])
T.check(g.title:find("KAZ",1,true),"found by its number")
go(desk(0),"BY NO",numbers[1],"SAVE","EMPTY")
T.check(said("Save completed"),"and saved")
T.eq(p.services.activities.others["1"].number,numbers[1],"in the first place")
go(desk(0),"BY NO",numbers[1],"SAVE")
T.check(said("can't be saved again"),"once is enough")
go(desk(0),"BY NO",numbers[2],"SAVE","KAZ")
T.eq(p.services.activities.others["1"].number,numbers[2],"another takes its place")
broken=true
go(desk(0),"BY NO",numbers[3],"SAVE","EMPTY")
broken=false
T.check(not p.services.activities.others["2"],"a save that fails leaves the place empty")
go(desk(0),"BY NO","059999999999")
T.check(said("No matching"),"a number nobody has")
go(desk(0),"BY NO",false,"QUIT")
T.check(said("done"),"out of the number")

-- Rows and videos that aren't to be trusted.
local function each(label,change,whole)
  server.bend=function(o)
    local fresh=Encoder.decode(Encoder.encode({head=o.head,data=o.data or false}))
    o.head,o.data=fresh.head,fresh.data or nil
    if not whole or o.data then change(o) end
  end
  if not whole then
    go(desk(0),"NEWEST")
    T.check(said("No matching"),label.." isn't in a list")
  end
  go(desk(0),"BY NO",numbers[1])
  T.check(said("problem with the Battle Video"),label.." isn't taken")
  server.bend=nil
end
each("a line there isn't",function(o) o.head.type=99 end)
each("a car of a half",function(o) o.head.streak=1.5 end)
each("a name with a command",function(o) o.head.name="{be01:0}" end)
each("a species there isn't",function(o) o.head.cast[1][1].species=9999 end)
each("one side",function(o) o.head.cast[2]=nil end)
each("no video",function(o) o.data=nil end,true)
each("answers that aren't any",function(o) o.data.video.log="xx" end,true)
each("a level of 200",function(o) o.data.video.party[1].level=200 end,true)
each("a Trainer there isn't",function(o) o.data.video.foe.id=9999 end,true)
each("a nickname with a command",function(o) o.data.video.party[1].nickname="{be01:0}" end,true)

-- In the Vs. Recorder.
local own=p.services.activities
go(function() Recorder.open(g) end,"OTHER VIDEOS","Zoé","VIEW BATTLE VIDEO")
T.eq(played,2,"one of others plays in the Vs. Recorder")
go(function() Recorder.open(g) end,"OTHER VIDEOS","Zoé","DELETE OTHER")
T.eq(own.others,nil,"and can be deleted") T.check(own.video~=nil,"which leaves the player's own")
for _,bad in ipairs({"x",{["4"]={}},{["1"]={name="A",number="1"}},{["1"]={name="A",number=numbers[1],video={}}}}) do
  own.others=bad
  T.check(not Profile.valid(p,g.field,g.battle),"a save with something else there is refused")
end
own.others=nil

-- Without a server, and with one that has no videos.
server.away=true
go(desk(0)) T.check(said("An error occurred") and said("done"),"without a server the script goes on")
server.away=false
local begin=server.transport.begin
server.transport.begin=function() return {status="ok",code=200,body='{"v":1,"features":{"gts":1}}'} end
go(desk(0)) T.check(said("getting things ready") and said("done"),"a server without videos")
server.transport.begin=begin
go(desk(1)) T.check(said("getting things ready") and said("done"),"Musical Photos aren't there yet")
-- The other counter: Musical Photos.
local Photos=require("tests.gen5._black_photos")
local seen={}
package.loaded["src.core.game5.activities.MusicalPhoto"]={open=function(_,photo) seen[#seen+1]=photo end}
local other=require("tests.gen4.support.photos").new()
Link.transport=other.transport
for i,name in ipairs({"KAZ","RIN"}) do other.put("musicals",{photo=Photos.make(i)},name) end
go(desk(1),"SEND PHOTO") T.check(said("no saved data"),"no photo to send")
local state=require("src.core.game5.activities.MusicalRecords").state(p)
state.photo=Photos.make(9)
go(desk(1),"SEND PHOTO","QUIT") T.eq(#other.posts.musicals,2,"QUIT sends nothing")
go(desk(1),"SEND PHOTO","SEND") T.eq(#other.posts.musicals,3,"the photo is sent")
T.same(other.posts.musicals[1].head,{photo=Photos.make(9)},"as it is")
go(desk(1),"SEND PHOTO","SEND") T.check(said("can't be sent again"),"only once")
seen={}
go(desk(1),"VIEW PHOTOS","NEWEST","RIN",false,"QUIT","QUIT") T.check(said("done"),"out again")
T.same(seen,{Photos.make(2)},"the one of RIN is shown")
go(desk(1),"VIEW PHOTOS","MON","STU",g.text:get(70,495)) T.eq(other.bodies[#other.bodies].species,495,"by a Pokemon")
T.eq(#g.rows,3,"all of them had it")
other.bend=function(post) post.head.photo.show=9 end
go(desk(1),"VIEW PHOTOS","NEWEST") T.check(said("No matching Musical Photo"),"what is no photo isn't shown")
other.bend=nil
other.features.musicals=nil
go(desk(1)) T.check(said("done") and #lines==2,"a server without them lets the player go")
other.away=true
go(desk(1)) T.check(said("done") and said("error"),"and so does none at all")

T.finish("Black shared Battle Videos")
