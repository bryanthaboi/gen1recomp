-- Offline input uses only the supplied file or a generated puff of air.
local Binary=require("src.import.gen5.Binary")
local Mic={}
local rate=16000
Mic.samplesPerFrame=rate*560190/33513982

function Mic.clip(file,allocate)
  local n=file:getSize()
  assert(n>=44 and n<=1024*1024)
  local data=file:read(n)
  assert(#data==n and data:sub(1,4)=="RIFF" and data:sub(9,12)=="WAVE")
  local r=Binary.reader(data)
  local limit,p=r.u32(4)+8,12
  assert(limit<=n)
  local channels,hz,start,size
  while p+8<=limit do
    local id,len=r.sub(p,4),r.u32(p+4)
    p=p+8
    assert(p+len<=limit)
    if id=="fmt " then
      assert(len>=16 and r.u16(p)==1 and r.u16(p+14)==16)
      channels,hz=r.u16(p+2),r.u32(p+4)
      assert((channels==1 or channels==2) and r.u16(p+12)==channels*2)
      assert(hz>=8000 and hz<=48000)
    elseif id=="data" then
      start,size=p,len
    end
    p=p+len+len%2
  end
  local stride=channels*2
  assert(size>0 and size%stride==0)
  local length=math.min(rate*5,math.floor(size/stride*rate/hz))
  assert(length>0)
  local pcm=allocate and allocate(length) or {}
  for i=0,length-1 do
    local first=math.floor(i*hz/rate)
    local last=math.max(first,math.floor((i+1)*hz/rate)-1)
    local sum=0
    for j=first,last do
      local at=start+j*stride
      sum=sum+r.s16(at)
      if channels==2 then sum=sum+r.s16(at+2) end
    end
    local sample=sum/((last-first+1)*channels)
    pcm[i]=sample<0 and math.ceil(sample) or math.floor(sample)
  end
  return {pcm=pcm,length=length,at=0}
end

function Mic.puff(pcm,seed)
  for i=0,267 do
    seed=(seed*16807)%2147483647
    pcm[i]=(seed%50001)-25000
  end
  return seed
end

return Mic
