-- Transient field objects. A street manager owns its own pool and timers.
-- These actors steer around the player without changing the walking grid.
local Binary=require("src.import.gen5.Binary")
local Nitro=require("src.core.game4.Nitro")
local Clock=require("src.core.game5.Clock")
local Text=require("src.core.game5.Text")
local Crowd={}
local floor=math.floor
local problem="Missing or damaged street data. Please re-import Black."
local names={[0]="up","down","left","right"}
local dx={up=0,down=0,left=-1,right=1}
local dy={up=-1,down=1,left=0,right=0}
local opposite={up="down",down="up",left="right",right="left"}

-- ARM9 0x20113f0, same four seasonal boundaries used by field lighting.
local hours={{5,10,17,20},{4,9,19,21},{6,10,17,20},{7,11,17,19}}
local function interval(street,p)
  local date=Clock.date(p)
  local season=p and p.season or (date.month-1)%4+1
  for i,h in ipairs(hours[season]) do
    if date.hour<h then return street.rates[i==1 and 5 or i-1] end
  end
  return street.rates[4]
end

local function decode(field,id)
  local archive=field.cart:archive("a/1/8/6")
  local zones=Binary.reader(archive.member(5))
  local models=Binary.reader(archive.member(6))
  assert(archive.count==7 and zones.size==20 and models.size==80 and zones.u32(16)==0)
  local index
  for i=0,3 do
    if zones.u32(4*i)==id then assert(not index); index=i end
  end
  local r=Binary.reader(archive.member(assert(index)))
  assert(r.size==50 and r.u8(12)==2 and r.u8(13)>=1 and r.u8(13)<=4)
  local data={rates={},pool={},lanes={},duration=r.u8(24)}
  assert(data.duration==6 or data.duration==2)
  for i=1,5 do
    local rate=r.s16(2*i-2)
    assert(rate>0)
    data.rates[i]=rate
  end
  local records={}
  for at=0,64,16 do
    local model=models.u32(at)
    assert(not records[model] and field.models[model])
    local variants={}
    for j=1,6 do
      local script=models.u16(at+2+2*j)
      assert(script>=10350 and script<=10377)
      variants[j]=script
    end
    records[model]=variants
  end
  for i=1,r.u8(13) do
    local model=r.u16(12+i*2)
    local texture=assert(field.models[model])
    local set=Nitro.textures(field.cart:member("a/0/4/9",texture))
    data.pool[i]={model=model,texture=texture,compact=#set.textureByIndex==6,
      variants=assert(records[model])}
  end
  local matrix=field:zone(field:mapName(id)).matrix
  for at=26,38,12 do
    local lane={y=r.u16(at),last=r.u16(at+2),left=r.u16(at+4),right=r.u16(at+6),
      dir=names[r.u16(at+8)],distance=r.u16(at+10),timer=0}
    assert(lane.dir and dy[lane.dir]~=0 and lane.y==lane.last and lane.left<=lane.right
      and lane.right<matrix.width*32 and lane.y<matrix.height*32 and lane.distance>0)
    -- Zone 32 starts at y=16 and walks 63 steps, including the off-map
    -- tail. Bound the travel count independently from the spawn point.
    assert(lane.distance<matrix.height*32)
    data.lanes[#data.lanes+1]=lane
  end
  data.first,data.count=r.u8(22),r.u8(23)
  local text=Text.new(field.cart)
  assert(data.count>0 and data.first+data.count<=text:bank(159,true).u16(2))
  data.lines={}
  for j=0,data.count-1 do data.lines[j]=text:get(159,data.first+j,true) end
  return data
end

-- A private random stream keeps the cosmetic choices out of battle rolls.
local function roll(s)
  s.seed=s.seed*48271%2147483647
  return s.seed
end

-- Overlay 55 +5dc. The same roll chooses a column and the one-in-ten
-- interactive walker. Only one such walker approaches along a column.
local function spawn(s,lane,offset)
  local slot
  for _,a in ipairs(s.slots) do
    if not a.active then slot=a break end
  end
  if not slot then return false end
  local n=roll(s)
  local x=lane.left+n%(lane.right-lane.left+1)
  local y=lane.y+offset*dy[lane.dir]
  local special=n%10==0
  for _,a in ipairs(s.slots) do
    if a.active and a.special and a.x==x then
      if a.y==y then return true end
      if (a.y-y)*dy[lane.dir]>0 then special=false break end
    end
  end
  slot.active,slot.special,slot.lane=true,special,lane
  slot.x,slot.y,slot.dir=x,y,lane.dir
  slot.remaining,slot.progress=lane.distance-offset,0
  slot.side,slot.script,slot.step=nil,nil,nil
  return true
end

function Crowd.init(field,s,p)
  local ok,data=pcall(decode,field,s.id)
  if not ok then return nil,problem end
  s.rates,s.duration,s.lanes=data.rates,data.duration,data.lanes
  s.lines,s.count=data.lines,data.count
  s.seed=s.seed or (os.time()+s.id)%2147483646+1
  s.elapsed,s.ticks=0,0
  for i,a in ipairs(s.slots) do
    local entry=data.pool[roll(s)%#data.pool+1]
    a.id,a.model,a.texture,a.compact=47+i,entry.model,entry.texture,entry.compact
    a.variant=entry.variants[roll(s)%6+1]
    a.jitter=(roll(s)%32768-16384)/65536
    a.active=false
  end
  -- +69c spaces the initial population in sixths even on a faster street.
  local rate=interval(s,p)
  for _,lane in ipairs(s.lanes) do
    for i=0,floor(6*lane.distance/rate)-1 do
      if not spawn(s,lane,floor(i*rate/6)) then break end
    end
  end
  local n=roll(s)
  s.delay,s.messageIndex=16+n%rate,n%16+1
  return true
end

-- Compare both occupied grid endpoints during an in-progress step (+958).
local function ahead(a,x,y,lo,hi)
  local d=(y-a.y)*dy[a.lane.dir]
  return x==a.x and d>=lo and d<=hi
end

local function obstacle(a,g,actors,slots)
  local p,m=g.player,g.motion
  local limit=a.special and 1 or 2
  local function near(x,y)
    return ahead(a,x,y,0,limit)
  end
  if near(p.x,p.y) or m and near(p.x+m.x,p.y+m.y) then return p.dir end
  for _,other in ipairs(actors) do
    if not other.hidden and near(other.x,other.y) then return other.dir end
  end
  for _,b in ipairs(slots) do
    if b~=a and b.active and b.special and (near(b.x,b.y)
      or b.step and near(b.x+dx[b.dir],b.y+dy[b.dir])) then return b.dir end
  end
end

-- +414 retains the chosen sidestep direction and reverses at a lane edge.
local function sidestep(s,a,dir)
  local side=a.side
  if not side then
    if dx[dir]==0 then side=roll(s)%2==0 and "left" or "right"
    else side=opposite[dir] end
  end
  local x=a.x+dx[side]
  if x<a.lane.left or x>a.lane.right then side=opposite[side] end
  a.side=side
  return side
end

local function advance(s,a,g,actors)
  if a.step then
    a.progress=a.progress+1
    if a.progress<s.duration then return end
    a.x,a.y=a.x+dx[a.dir],a.y+dy[a.dir]
    a.step,a.progress=nil,0
  end
  if a.remaining==0 then
    if a.retiring then a.active,a.retiring=false,nil else a.retiring=true end
    return
  end
  local p,m=g.player,g.motion
  if a.special and (ahead(a,p.x,p.y,1,1) or m and ahead(a,p.x+m.x,p.y+m.y,1,1)) then
    a.script=a.variant
    return
  end
  a.script=nil
  local dir=obstacle(a,g,actors,s.slots)
  if dir then
    a.dir=sidestep(s,a,dir)
    a.special=false
  else
    a.dir=a.lane.dir
    a.remaining=a.remaining-1
  end
  a.step=true
end

local function tick(g,s,rate,actors)
  for _,lane in ipairs(s.lanes) do
    if lane.timer<rate then lane.timer=lane.timer+1
    elseif spawn(s,lane,0) then lane.timer=0 end
  end
  for _,a in ipairs(s.slots) do
    if a.active then advance(s,a,g,actors) end
  end
  -- +ab4 rotates through sixteen fixed screen positions. Minimum delay
  -- is sixteen ticks, so the prior two-row message has already expired.
  s.delay=s.delay-1
  if s.delay==0 then
    s.message={line=s.lines[roll(s)%s.count],index=s.messageIndex,age=0}
    s.messageIndex=s.messageIndex%16+1
    s.delay=16+roll(s)%rate
  end
  if s.message then
    s.message.age=s.message.age+1
    if s.message.age>=16 then s.message=nil end
  end
end

function Crowd.update(g,s,dt)
  if not s.lanes or g.player.map~=g.field:mapName(s.id) then return end
  s.elapsed=s.elapsed+dt
  local target=floor(s.elapsed*30+1e-7)
  if target<=s.ticks then return end
  local rate,actors=interval(s,g.player),g.field:actors(g.player)
  while s.ticks<target do
    tick(g,s,rate,actors)
    s.ticks=s.ticks+1
  end
end

function Crowd.at(field,x,y)
  for _,s in ipairs(field.streetManagers or {}) do
    if s.id==field.activeStreet then
      for _,a in ipairs(s.slots) do
        if a.active and a.script and a.x==x and a.y==y then return a end
      end
    end
  end
end

function Crowd.spoken(a)
  a.script,a.special=nil,false
end

function Crowd.draw(field,p,_,actor)
  for _,s in ipairs(field.streetManagers or {}) do
    if s.lanes and p.map==field:mapName(s.id) then
      for _,a in ipairs(s.slots) do
        if a.active then
          local t=a.progress/s.duration
          local frame=a.step and t<0.5 and 1+(a.compact and 0 or (a.x+a.y)%2) or 0
          actor(a.texture,a.dir,frame,a.x+t*dx[a.dir]+a.jitter,a.y+t*dy[a.dir],0)
        end
      end
    end
  end
end

-- Upper-left tile coordinates, overlay 55 +c20 and +c10.
local columns={1,22,2,20,4,21,3,19,1,19,2,22,3,20,4,21}
local rows={6,2,17,14,17,10,14,2,10,17,10,6,2,6,14,6}
function Crowd.bubbles(field,p)
  for _,s in ipairs(field.streetManagers or {}) do
    if s.message and p.map==field:mapName(s.id) then
      s.font=s.font or require("src.core.game5.Font").new(field.cart,1)
      local i=s.message.index
      local x,y=columns[i]*8,rows[i]*8
      local lg=love.graphics
      lg.push("all")
      lg.setColor(1,1,1,0.9)
      lg.rectangle("fill",x,y,64,16,3,3)
      s.font:draw(s.message.line,x+32,y,{align="center"})
      lg.pop()
    end
  end
end

function Crowd.release(_,s)
  for _,a in ipairs(s.slots) do
    for k in pairs(a) do a[k]=nil end
  end
  s.lanes,s.rates,s.lines,s.message,s.font=nil,nil,nil,nil,nil
end

return Crowd
