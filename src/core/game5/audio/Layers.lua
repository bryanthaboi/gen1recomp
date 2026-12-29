-- Musicians who add their own part to a town's song. a/1/4/7 pairs each
-- song with nine groups of tracks. Group 0 always plays.
local Binary=require("src.import.gen5.Binary")
local Layers={archive="a/1/4/7"}
Layers.__index=Layers
local floor=math.floor

function Layers.load(cart)
  local archive,out=cart:archive(Layers.archive),{}
  for i=0,archive.count-1 do
    local r=Binary.reader(archive.member(i))
    local record={song=r.u32(0),ticks=r.u16(22),groups={},zones={}}
    for n=0,8 do
      local mask,tracks=r.u16(4+n*2),{}
      for track=0,15 do
        if floor(mask/2^track)%2==1 then tracks[#tracks+1]=track end
      end
      record.groups[n]=tracks
    end
    for n=0,r.u8(24)-1 do record.zones[r.u16(25+n*2)]=true end
    out[#out+1]=record
  end
  return out
end

-- ARM9 0x0202c1d4 starts every part silent on a change of song.
function Layers.enter(g)
  local field,audio=g.field,g.audio
  if not field.cart or not audio then return end
  if not field.songLayers then
    local ok,list=pcall(Layers.load,field.cart)
    field.songLayers=ok and list or {error=list}
  end
  local zone=field:zone(g.player.map)
  local found
  for _,record in ipairs(field.songLayers) do
    if zone and record.zones[zone.id] then found=record end
  end
  if found and audio.layers and audio.layers.record==found then return end
  audio.layers=found and setmetatable({record=found,time={},on={}},Layers) or nil
end

function Layers:level(n)
  local t=math.min(1,floor(self.time[n] or self.record.ticks)/self.record.ticks)
  return floor(127*(self.on[n] and t or 1-t))
end

function Layers:apply(song)
  if self.song~=song then self.song,self.sent=song,{} end
  for n=1,8 do
    local level=self:level(n)
    if self.sent[n]~=level then
      self.sent[n]=level
      for _,track in ipairs(self.record.groups[n]) do song:setTrackVolume(track,level) end
    end
  end
end

function Layers:set(n,on)
  assert(n>=1 and n<=8,"unknown song layer")
  if (self.on[n] or false)~=on then self.on[n],self.time[n]=on,0 end
end

function Layers.update(audio,dt)
  local self=audio.layers
  if not self then return end
  for n,time in pairs(self.time) do self.time[n]=math.min(self.record.ticks,time+dt*30) end
  if audio.song and audio.id==self.record.song then self:apply(audio.song) end
end

local function active(s)
  local layers=s.g.audio.layers
  if not layers then
    local list=s.g.field.songLayers
    error(list and list.error or "no song layers in this zone",0)
  end
  return layers
end

function Layers.install(C)
  C[0xa3]=function(s) active(s):set(s:value(),true) end
  C[0xa4]=function(s) active(s):set(s:value(),false) end
  C[0xa5]=function(s)
    local dest,n=s:word(),s:value()
    s:write(dest,active(s).on[n] and 1 or 0)
  end
end

return Layers
