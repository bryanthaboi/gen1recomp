-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/chatter_test.lua
-- Chatter: teaching Chatot a saying with the microphone, what a save keeps,
-- where it is heard, and what its loudness does in battle.
local T=require("tests.harness").suite("HeartGold Chatter")
local Chatot=require("src.core.game4.Chatot")

-- ------- four bits for each sample
do
  local wave={}
  for i=1,2000 do wave[i]=((i%256)-128)/128 end
  local text=Chatot.encode(wave)
  T.check(Chatot.valid(text),"a recording is 1000 bytes of text")
  local back=Chatot.decode(text)
  T.eq(#back,2000,"2000 samples")
  -- -127 to -112 are -112, everything around the middle is nothing.
  T.same({back[1],back[16],back[17],back[113],back[128],back[143],back[144],back[255]},
    {-112,-112,-96,0,0,0,16,112},"rounded towards zero")
  T.eq(Chatot.encode({}),("88"):rep(1000),"what is missing is silence")
  T.check(not Chatot.valid(text:sub(2)) and not Chatot.valid(nil) and not Chatot.valid(5),"nothing else is one")
end
local function loud(byte) return ("88"):rep(15)..("%02x"):format(byte)..("88"):rep(984) end
T.same({Chatot.chance(nil),Chatot.chance(loud(0)),Chatot.chance(loud(29)),Chatot.chance(loud(30)),Chatot.chance(loud(127)),
  Chatot.chance(loud(128)),Chatot.chance(loud(225)),Chatot.chance(loud(226)),Chatot.chance(loud(255))},
  {0,0,0,30,30,10,10,0,0},"the byte that says how loud it is")

-- ------- the microphone
-- opts: rates that work, zeros before the first sound, value of the rest.
local function microphone(opts)
  local log={}
  local device={}
  function device:start(count,rate,bits,channels)
    log[#log+1]=rate
    if not opts.rates[rate] or bits~=16 or channels~=1 then return false end
    self.rate,self.at=rate,0
    return true
  end
  local function data(self,count)
    local from=self.at
    self.at=from+count
    return {getSampleCount=function() return count end,getSample=function(_,i)
      local n=from+i
      if n<(opts.zeros or 0) then return 0 end
      return opts.wave(n-(opts.zeros or 0),self.rate)
    end}
  end
  function device:getData() return data(self,400) end
  function device:stop() log.stopped=true return data(self,2*self.rate) end
  love=love or {}
  love.audio={getRecordingDevices=function() log.asked=true return opts.none and {} or {device} end}
  return log
end
local before=love
do
  local log=microphone({rates={[16000]=true},zeros=900,wave=function(n,rate) return (n*2000/rate)%2<1 and .5 or -.5 end})
  local recorder=Chatot.recorder()
  T.same({log[1],log[2]},{8000,16000},"the first rate that the device can do")
  T.check(not recorder:poll() and not recorder:poll(),"zeros only: the system hasn't said yes yet")
  T.check(recorder:poll(),"there it is")
  local got=Chatot.decode(recorder:finish())
  T.same({got[1],got[2],got[3],got[1999],got[2000]},{64,-64,64,64,-64},"every eighth sample from the first sound on")
  T.check(log.stopped,"the microphone is off again")
  microphone({none=true})
  T.eq(Chatot.recorder(),nil,"no microphone")
  microphone({rates={}})
  T.eq(Chatot.recorder(),nil,"or one that doesn't start")
  love.audio={}
  T.eq(Chatot.recorder(),nil,"or a version without any")
  -- An app on a Mac that gives no reason would be ended by the system.
  local dir=os.tmpname()
  os.remove(dir)
  os.execute("mkdir -p '"..dir.."/MacOS'")
  local function app(text)
    local file=assert(io.open(dir.."/Info.plist","wb"))
    file:write(text)
    file:close()
    local log=microphone({rates={[8000]=true},wave=function() return 1 end})
    love.system={getOS=function() return "OS X" end}
    love.filesystem={getExecutablePath=function() return dir.."/MacOS/love" end}
    return Chatot.recorder()~=nil,log.asked
  end
  T.same({app("<key>CFBundleName</key>")},{false},"without a reason it isn't even asked for")
  T.same({app("<key>NSMicrophoneUsageDescription</key>")},{true,true},"with one it is")
  os.execute("rm -r '"..dir.."'")
  love.system,love.filesystem=nil,nil
end

-- ------- the sound itself
do
  local Audio=require("src.core.game4.Audio")
  local made={}
  love.math={random=function(_,b) return b end}
  love.sound={newSoundData=function(count,rate)
    local data={count=count,rate=rate,values={},release=function() end}
    function data:setSample(i,side,v) if side==1 then self.values[i]=v end end
    made[#made+1]=data
    return data
  end}
  love.audio={newSource=function(data)
    return {data=data,play=function(s) s.playing=true return true end,stop=function(s) s.playing=false end,
      isPlaying=function(s) return s.playing end,setPitch=function(s,v) s.pitch=v end,setVolume=function() end,
      release=function(s) s.gone=true end,clone=function(s) return s end}
  end}
  local text=loud(127)
  local audio=setmetatable({effects={},modes={},durations={},voices={},tails={},elapsed=0,sfxGain=1,
    archive={cry=function() return ("\64"):rep(100),8000 end,
      sequence=function() return "\60\127\0\255",0,120 end,
      instrument=function() return {root=60,pan=0,attack=127,decay=127,sustain=1,release=127} end},saying=function() return text end},{__index=Audio})
  audio:cry(441)
  local function says() return audio.effects.chatot==audio.lastCry end
  local data=audio.lastCry.data
  local held=data.count/2000
  T.check(held>13 and held<13.2 and data.values[0]==data.values[12],"each sample is held, up to a quarter less")
  local first=audio.lastCry
  audio:cry(441,"faint")
  T.check(says() and audio.lastCry.data.count==data.count,"it says it when it faints, too")
  T.check(first.gone,"a new saying replaces the old one")
  audio:cry(441,7)
  T.check(not says(),"a changed cry is the ordinary one")
  audio:cry(441,"plain")
  T.check(not says(),"and so is one that belongs to somebody else")
  audio:cry(17)
  T.check(not says(),"others say nothing")
  text=nil
  audio:cry(441,"weak")
  T.check(not says() and audio.lastCry.pitch==1,"without one it only has its ordinary cry")
end
love=before

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Boxes=require("src.core.game4.field.Boxes")
local DayCare=require("src.core.game4.field.DayCare")
local MenuMoves=require("src.core.game4.field.MenuMoves")
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")

-- ------- the script
local function start(saying,no)
  local p=route33(0,155)
  p.party={{species=155,isStarter=true,level=18},{species=441,level=30,moves={448,64},pid=9,nickname="POLLY"}}
  p.chatot=saying
  local r
  r=Run.new(cart,p,{onMessage=function(self,b,i)
    self.heard=self.heard or {}
    self.heard[#self.heard+1]=b.."/"..i
    self.refuse[8900]=no and no[b.."/"..i]
  end})
  r.heard={}
  return r
end
local function teach(r)
  local game,p=r.game,r.p
  local field
  for _,f in ipairs(MenuMoves.of(p.party[2])) do if f.move==448 then field=f end end
  T.check(field and MenuMoves.refusal(game,field)==nil,"Chatter can be used in the menu")
  MenuMoves.use(game,field,2)
  r:drain()
end
local sound={rates={[8000]=true},wave=function() return .9 end}
love=love or {}
do
  local log=microphone(sound)
  local seen
  local r=start()
  local set=Boxes.set
  Boxes.set=function(game,kind,value) if kind=="picture" and value then seen=value end return set(game,kind,value) end
  teach(r)
  Boxes.set=set
  T.same(r.heard,{"268/8","268/1","268/2"},"a first saying needs no question")
  T.check(Chatot.valid(r.p.chatot) and Chatot.decode(r.p.chatot)[1000]==112,"it is in the save")
  T.eq(seen and seen.species,441,"with its picture")
  T.check(seen and seen.moves and Boxes.frame({time=seen.at+60},seen)==6,"which has moved")
  T.check(not r.game.events.thread and Boxes.get(r.game,"picture")==nil,"and is gone")
  T.check(r:continue(),"Continue keeps it")
  T.check(Chatot.valid(r.p.chatot),"as it was")
  -- Another one, which is asked about.
  log.asked=nil
  local old=("80"):rep(1000)
  r=start(old,{["268/0"]=true})
  teach(r)
  T.same({r.heard,r.p.chatot},{{"268/0"},old},"no: the old saying stays")
  T.eq(log.asked,nil,"and nobody asks for the microphone")
  r=start(old)
  teach(r)
  T.same(r.heard,{"268/0","268/8","268/1","268/2"},"yes: a new one")
  T.check(r.p.chatot~=old,"in place of the old one")
end
do
  microphone({none=true})
  local r=start(nil,{["268/4"]=true})
  teach(r)
  T.same(r.heard,{"268/8","268/1","268/3","268/4"},"without a microphone it fails, as in the original")
  T.eq(r.p.chatot,nil,"with nothing learned")
  microphone({rates={[8000]=true},zeros=1e9,wave=function() return 0 end})
  r=start(nil,{["268/4"]=true})
  teach(r)
  T.same(r.heard,{"268/8","268/1","268/3","268/4"},"so it does if the system refuses")
end

-- ------- the Day Care
do
  local p=route33(0,155)
  p.party={{species=155,isStarter=true,level=18},{species=441,level=30,moves={448}},{species=441,level=9,moves={448}}}
  p.chatot=loud(0)
  require("src.core.game4.SaveCheck").prepare(cart,p)
  DayCare.put(cart,p,2)
  T.check(p.chatot,"another Chatot still knows it")
  DayCare.put(cart,p,2)
  T.eq(p.chatot,nil,"with the last one it is gone")
end

-- ------- battle
do
  local b={player={chatot=loud(127)}}
  local mine,foe,partner={species=441,volatile={}},{species=441,volatile={}},{species=441,volatile={}}
  b.position=function(_,mon)
    if mon==mine then return 1,1 elseif mon==partner then return 1,2 elseif mon==foe then return 2,1 end
  end
  b.partner={}
  T.same({Chatot.own(b,mine),Chatot.own(b,partner),Chatot.own(b,foe)},{true,false,false},"whose saying it is")
  T.eq(Chatot.own(b,{species=441,volatile={original={}}}),false,"not a copy's")
  local effect
  for _,row in pairs(require("src.core.game4.battle.effects.Secondary")) do
    if type(row)=="table" and row[267] then effect=row[267] end
  end
  effect=effect or require("src.core.game4.battle.effects.Secondary")[267]
  local function hits(user,saying)
    b.player.chatot=saying
    local n=0
    for roll=1,100 do
      local target={species=16,hp=10,name="A",ability=0,volatile={},stages={}}
      effect.hit({battle=b,user=user,target=target,random=function(max) return max==100 and roll or 1 end})
      if target.volatile.confused then n=n+1 end
    end
    return n
  end
  T.same({hits(mine,nil),hits(mine,loud(0)),hits(mine,loud(128)),hits(mine,loud(127)),hits(foe,loud(127))},
    {1,1,11,31,1},"how often it confuses, out of a hundred")
end
T.finish()
