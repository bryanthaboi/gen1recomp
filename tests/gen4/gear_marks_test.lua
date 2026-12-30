-- Marks and words on the Map Card: by key, by stylus, and what is kept.
-- Needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold map marks")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
love=setmetatable({},{__index=require("tests.love_stub")})
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
require("src.core.Input"):init()
love.mouse={isDown=function() return false end}
local EasyChat=require("src.core.game4.mail.EasyChat")
local Mail=require("src.core.game4.Mail")
local Marks=require("src.core.game4.GearMarks")
local Profile=require("src.core.game4.Profile")
local SaveData=require("src.core.SaveData")
local check,eq=T.check,T.eq
local real=EasyChat.pick

local town={map=60}
local word=25
local function open(p,stylus)
  local game={cart=cart,player=p,sounds={},font=require("src.core.game4.Font").new(cart)}
  game.audio={effect=function(_,id) game.sounds[#game.sounds+1]=id end}
  local closed={}
  local marks=Marks.new(game,town,"New Bark Town",stylus,function() closed[1]=true end)
  marks.touching=function(self) if self.finger then return self.finger[1],self.finger[2] end end
  return marks,game,closed
end
local function run(marks,n) for _=1,n or 1 do marks:update(1/30) end end
local function keys(marks,...) for _,key in ipairs({...}) do marks:action(key); run(marks) end end
local function ready(marks)
  local n=0
  while marks.rolled~=false and n<100 do run(marks); n=n+1 end
  return n
end
local function drag(marks,from,...)
  marks.finger=from
  marks:pointer(from[1],from[2])
  run(marks,2)
  for _,to in ipairs({...}) do marks.finger=to; run(marks) end
  marks.finger=nil
  run(marks,2)
end
local function kept(p) return p.mapMarks and p.mapMarks["60"] end

check(Marks.allowed(town) and not Marks.allowed(nil),"a place can have marks, the sea can't")
check(not Marks.allowed({map=521}) and not Marks.allowed({map=307}),"nor can the ruins of Sinjoh or the ship")

-- ------- by key
do
  local p=Profile.new(0,"Ethan")
  local marks,game,closed=open(p)
  eq(ready(marks),18,"dark, lit and unrolled")
  eq(table.concat(game.sounds," "),"2369 2372","with two sounds")
  local walk={}
  for _,key in ipairs({"right","right","right","down","down","right","up","up","left","left","up"}) do
    keys(marks,key)
    walk[#walk+1]=marks.at
  end
  eq(table.concat(walk," "),"1 2 3 7 8 8 7 3 2 1 5","how the buttons hang together")
  keys(marks,"up","left","z")
  check(marks.sub and marks.sub.kind=="icons","an empty place asks for a mark")
  keys(marks,"left","z")
  eq(kept(p).icons["1"],7,"the last of the eight")
  check(marks.sub,"and it may still be another")
  keys(marks,"right","right","z","x")
  eq(kept(p).icons["1"],1,"which takes its place")
  check(not marks.sub,"B is done with that")

  local asked
  EasyChat.pick=function(_,_,count,done) asked=count; done({word}) end
  keys(marks,"right","z")
  run(marks,14)
  eq(asked,1,"one word is picked")
  eq(kept(p).words["1"],word,"and written there")
  eq(marks.at,1,"with the cursor still on it")
  EasyChat.pick=function(_,_,_,done) done(nil) end
  keys(marks,"down","z")
  run(marks,14)
  check(not kept(p).words["3"],"no word, nothing written")

  keys(marks,"up","z")
  check(marks.sub.kind=="bin" and marks.open,"what is there can be thrown away")
  keys(marks,"x")
  check(kept(p).words["1"] and not marks.open,"or not")
  keys(marks,"z","z")
  check(not kept(p).words["1"] and not marks.sub,"it is gone")
  eq(game.sounds[#game.sounds],2374,"into the bin")
  keys(marks,"left","z","z")
  check(kept(p)==nil,"with nothing left the place has no marks")
  keys(marks,"x")
  run(marks,24)
  check(closed[1] and marks.sunk==0,"back at the map")
end

-- ------- by stylus
do
  local p=Profile.new(97,"Lyra")
  local marks,game,closed=open(p,true)
  ready(marks)
  drag(marks,{40+24*2,132},{100,100},{32,54})
  eq(kept(p).icons["3"],2,"dragged into the third place")
  eq(game.sounds[#game.sounds],2376,"where it sticks")
  drag(marks,{40,132},{200,100})
  local count=0
  for _ in pairs(kept(p).icons) do count=count+1 end
  eq(count,1,"dropped elsewhere it is not kept")
  drag(marks,{32,54},{136,34})
  check(kept(p).icons["2"]==2 and not kept(p).icons["3"],"moved to another place")
  drag(marks,{40+24*5,132},{32,34})
  drag(marks,{32,34},{136,34})
  eq(kept(p).icons["1"].." "..kept(p).icons["2"],"2 5","two change places")
  drag(marks,{32,34},{80,34})
  eq(kept(p).icons["1"],2,"a mark is no word")
  EasyChat.pick=function(_,_,_,done) done({word}) end
  drag(marks,{180,54})
  run(marks,14)
  eq(kept(p).words["4"],word,"a word by touching its line")
  drag(marks,{180,54},{80,34})
  check(kept(p).words["1"]==word and not kept(p).words["4"],"a word moves as well")
  p.map=p.map or 60
  eq(SaveData.encode(p),SaveData.encode(SaveData.decode(SaveData.encode(p))),"all of it can be saved and read again")
  marks.finger={136,34}
  marks:pointer(136,34)
  run(marks,2)
  marks.finger={70,80}
  run(marks)
  check(marks.open,"the lid opens under it")
  marks.finger=nil
  run(marks)
  check(not kept(p).icons["2"] and not marks.open,"thrown away")
  marks:action("left")
  run(marks)
  check(marks.at==7 and not marks.stylus,"the first key only shows the cursor")
  keys(marks,"right","z")
  check(marks.sub,"choosing a mark by key")
  drag(marks,{10,170})
  check(not marks.sub and marks.stylus,"a touch calls it off")
  drag(marks,{210,84})
  run(marks,24)
  check(closed[1],"Back")
end
EasyChat.pick=real

check(Mail.word(cart,word),"the word has a name")
return T.finish()
