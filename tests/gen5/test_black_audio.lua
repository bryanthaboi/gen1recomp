-- Exercise Black's SDAT with the same sequence renderer as live gameplay.
local Cart=require("src.import.gen5.Cart")
local Archive=require("src.core.game5.audio.Archive")
local Sequence=require("src.core.game5.audio.Sequence")

-- A steady note on a child track checks both normal and modulated pan.
local fixture={}
function fixture:sequence()
  return string.char(0x93,1,6,0,0,0xff,0xc0,32,0xcc,2,0xca,15,60,127,12,0xff),0,1
end
function fixture:instrument()
  return {wave={[0]=1,1,1,1,1,size=4,loop=0,rate=4000},
    root=60,pan=0,attack=127,decay=100,sustain=1,release=127}
end
local function checkPan(linear)
  local song=Sequence.new(fixture,1,linear)
  local l,r={},{}
  for i=1,1024 do l[i],r[i]=0,0 end
  assert(song:render(l,r,1024))
  return l[32]/r[32],l[1024]+r[1024]
end
local ratio,total=checkPan(Cart.linearPan)
assert(math.abs(ratio-95/32)<1e-10 and math.abs(total-1.4)<1e-10,"Black linear pan")
assert(math.abs(checkPan(nil)-math.sqrt(95/32))<1e-10,"default equal-power pan")

-- A muted child must advance even before it first becomes audible.
local partial=Sequence.new(fixture,1,Cart.linearPan)
partial:setTrackVolume(1,0)
local left,right={},{}
for i=1,512 do left[i],right[i]=0,0 end
partial:render(left,right,512)
assert(left[512]==0 and right[512]==0,"child starts muted")
partial:setTrackVolume(1,127)
partial:render(left,right,512)
assert(left[1]+right[1]>1.39,"unmute preserves note position")

local path=os.getenv("BLACK_ROM")
if not path then return end
local f=assert(io.open(path,"rb"))
local sdat=Cart.open(f:read("*a")):readSound()
local archive=Archive.new(sdat)
f:close()

for _,id in ipairs({495,498,501,504,506,572,643}) do
  local data,rate=archive:cry(id)
  assert(#data>1024 and rate>=8000 and data:find("[^%z]"),"bad cry "..id)
end
local l,r={},{}
local ids={1173,1003,1004,1007,1008,1009,1018,1037,1064,1085,1102,1161,
  1300,1301,1302,1303,1304,1351,1352,1356,1357,1361,1368,1369,1382,1387,1383,1391,1923,1956,1957,1976,2037}
for id=1114,1152 do ids[#ids+1]=id end
ids[#ids+1]=1169
for _,id in ipairs(ids) do
  local song=Sequence.new(archive,id,Cart.linearPan)
  local peak=0
  for _=1,64 do
    for i=1,1024 do l[i],r[i]=0,0 end
    local more=song:render(l,r,1024)
    for i=1,1024 do peak=math.max(peak,math.abs(l[i]),math.abs(r[i])) end
    if not more then break end
  end
  assert(peak>0,"silent sequence "..id)
end

-- A queueable device with one free block per update exercises the actual
-- player, mixer and device calls, including a boot with both sliders off.
local function buffer()
  return {peak=0,release=function() end,setSample=function(self,i,channel,x)
    assert(math.abs(x)<=1,"clipped PCM")
    self.peak=math.max(self.peak,math.abs(x))
  end}
end
local function source(data)
  return {
    peak=data and data.peak or 0, release=function() end,
    setVolume=function(self,v) self.volume=v end,
    setPitch=function(self,v) self.pitch=v end,
    queue=function(self,block) self.peak=math.max(self.peak,block.peak);block.peak=0 end,
    getFreeBufferCount=function() return 1 end,
    isPlaying=function(self) return self.active end,
    play=function(self) self.active=true end,
    stop=function(self) self.active=false end,
    pause=function(self) self.active=false end,
  }
end
local original=love
love={sound={newSoundData=buffer},audio={newQueueableSource=function() return source() end,newSource=source}}
local cart=Cart.new(function(path) assert(path==Cart.sound);return sdat end)
local audio=require("src.core.game5.Audio").new(cart,{musicVol=0,sfxVol=0})
assert(not audio.source)
audio:applyOptions(cart,{musicVol=4,sfxVol=0,heartgoldMusicVol=0},1037)
local road=audio.song
assert(road and road.tracks[9].gain==0 and road.tracks[10].gain==0,"Route 1 starts still")
for i=1,32 do audio:roadMovement(1/60,true);audio:update(1/60) end
assert(road.tracks[9].gain==1 and road.tracks[10].gain==1,"walking adds percussion")
assert(audio.source.active and audio.source.peak>0 and audio.source.volume==4/7)
audio:roadMovement(16/30,false)
assert(road.tracks[9].gain==0 and road.tracks[10].gain==0 and audio.song==road)
assert(not audio:effect(1352),"SFX slider is muted")
audio:fanfare(1304)
assert(audio.jingle.active and audio.jingle.peak>0 and audio.jingle.volume==4/7 and not audio.source.active)
audio:update(audio.jingleLeft)
assert(audio.source.active and audio.song==road,"field music resumes after the fanfare")
audio:play(1133,true)
local battle=audio.song
audio:play(1146)
for i=1,16 do audio:update(1/30) end
local frozen=battle.clock
audio:update(1/30)
assert(battle.clock==frozen and audio.id==1146,"low HP theme suspends rival music")
audio:play(1133)
assert(audio.song==battle and battle.clock>frozen,"healing resumes the same score")
audio:play(1146)
audio:play(1149,true)
assert(not audio.suspended and audio.id==1149,"victory discards suspended music")
audio:applyOptions(cart,{musicVol=0,sfxVol=7,heartgoldSfxVol=0})
audio:fanfare(1301)
assert(not audio.jingle,"reward jingles use the music slider")
assert(audio:effect(1552) and audio:effect(1561) and audio:effectPlaying(1552),"distinct Black battle cues")
-- The cut-in of N's battles opens with an endless note on player 1.
assert(archive:player(2006)==1 and archive:player(1941)==1 and archive:player(2015)==3)
assert(audio:effect(2006) and audio:effect(2015) and audio:effectPlaying(2006),"other players leave it alone")
assert(audio:effect(1941) and not audio.effects[2006].active,"the next sound on its player ends it")
assert(audio:effectPlaying(1941) and audio:effectPlaying(2015))
assert(audio:effect(1553,1,0.5) and audio.effects[1553].volume==0.425)
assert(audio:effect(1553) and audio.effects[1553].volume==0.85,"per-cue volume resets")
assert(audio:cry(643) and audio.lastCry.peak>0 and audio.lastCry.active,"Reshiram on SFX")
assert(not audio:effect(2075) and not audio:effect(1349),"reject end marker and gaps")
audio:stop()
love=original
print(("Black audio passed for %d sequences and 7 cries"):format(#ids))
