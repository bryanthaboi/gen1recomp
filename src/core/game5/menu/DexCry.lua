-- The CRY page, overlay 208 0x021c2560.
local Info=require("src.core.game5.menu.DexInfo")
local DSAudio=require("src.mods.DSAudio")
local Cry={}
local path="a/1/5/9"
local floor,min,max=math.floor,math.min,math.max
local WIDTH,MIDDLE=248,55

local function rgb(r,g,b) return {r/255,g/255,b/255} end
local light={color=rgb(255,255,255),shadow=rgb(165,165,173)}

local function id(s) return s.list[s.index] end

-- 0x021c3840. A column of the scope is 1/120 of a second.
local function wave(g,species)
  if not g.audio.archive then return nil,0 end
  local bytes,rate=DSAudio.cry(g.audio,species)
  local columns,from={},1
  while from<=#bytes and #columns<960 do
    local to=min(#bytes,floor((#columns+1)*rate/120))
    local low,high=500,-500
    for i=from,to do
      local v=bytes:byte(i)
      v=(v>=128 and v-256 or v)*47*127/16384
      v=v<0 and math.ceil(v) or floor(v)
      low,high=min(low,v),max(high,v)
    end
    columns[#columns+1]={max(low,-MIDDLE),min(high,MIDDLE)}
    from=to+1
  end
  return columns,#bytes/rate
end

function Cry.enter(g,s)
  s.source,s.sent,s.since=nil,0,nil
  s.scope,s.head,s.frame,s.timer,s.size={},0,floor(g.time*60),0,1
end

local function play(g,s)
  g.audio:cry(id(s))
  if s.waveOf~=id(s) then
    s.wave,s.seconds=wave(g,id(s))
    s.waveOf=id(s)
  end
  s.source,s.sent,s.since,s.timer=s.wave,0,g.time,0
end

function Cry.press(g,s,key)
  if key=="a" then play(g,s) return true end
  return key=="l" or key=="r" or key=="start" or key=="select"
end

function Cry.tap(g,s,x,y)
  if y<168 then play(g,s) return true end
end

function Cry.update(g,s)
  local now=floor(g.time*60)
  for _=s.frame+1,min(now,s.frame+WIDTH) do
    for _=1,2 do
      s.head=s.head%WIDTH+1
      s.sent=s.sent+1
      s.scope[s.head]=s.source and s.source[s.sent] or false
    end
    -- 0x021c301c
    local by=s.since and 0.01 or -0.01
    s.size=max(1,min(1.1,s.size+by))
  end
  s.frame=now
  if s.since then
    s.timer=min(s.seconds,g.time-s.since)
    if s.timer>=s.seconds then s.since=nil end
  end
end

function Cry.ground(g,s,a,upper)
  if upper then return a.wall(2) end
  a.floor(41,2)
end

function Cry.draw(g,s,a,upper)
  local lg=love.graphics
  if upper then
    lg.setColor(1,1,1,0.75)
    a.cell(path,24,30,0,8,128,96,nil,4)
    lg.setColor(1,1,1)
    require("src.core.game5.menu.DexDetail").put(g,g.text:get(70,id(s)),128,41,light,"center")
    lg.setColor(1,1,1)
    return g.battle:still(Info.mon(g,id(s)),128,128-48*(s.size-1),s.size)
  end
  lg.setColor(1,1,1)
  for i=1,WIDTH do
    local c=s.scope[(s.head+i-1)%WIDTH+1]
    local low,high=c and c[1] or 0,c and c[2] or 0
    lg.rectangle("fill",7+i,16+MIDDLE-high,1,high-low+1)
  end
  lg.setBlendMode("alpha","premultiplied")
  lg.setColor(1,1,1,0.5)
  a.screen(11,42,1,0,0)
  lg.setBlendMode("alpha")
  lg.setColor(1,1,1)
  a.cell(path,13,27,40,3,200,120,nil,4)
  a.cell(path,13,27,39,3,216,120,nil,4)
  local time=floor(s.timer*100+0.5)
  for i=0,3 do
    local digit=floor(time/10^(3-i))%10
    a.cell(path,13,27,digit==0 and 38 or 28+digit,3,200+8*i+(i>1 and 8 or 0),120,nil,4)
  end
end

return Cry
