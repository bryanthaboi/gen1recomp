-- The mine has three overlapping decks above the ordinary collision grid.
-- IRBO overlay 43 registers eight fixed rectangles (+0xe50, stride 20)
-- followed by six movable ones (+0xdc0, stride 24). Coordinates are tiles,
-- heights are signed field units (12 fractional bits in the original rows).
local Binary=require("src.import.gen5.Binary")
local Scenes=require("src.core.game5.Scenes")
local Lifts={missing="Missing or damaged lift data. Please re-import Black."}

local function rect(x,y,width,height,level)
  return {x=x,y=y,width=width,height=height,level=level}
end
local entry=rect(13,24,5,3,800)
local lobby=rect(5,3,5,3,0)
local decks={
  rect(7,19,17,1,800),rect(7,23,17,1,800),entry,
  rect(7,19,17,1,640),rect(7,20,1,3,640),rect(7,23,17,1,640),
  rect(7,19,6,1,480),rect(7,23,11,1,480),
}
local function stops(x,y,w,high,low)
  return {rect(x,y,w,3,high),rect(x,y,w,3,low)}
end
-- Script 194 entry 15 initializes flags 10..15. A set flag selects
-- the lower stop, including the three lifts that start downstairs.
local lifts={
  stops(18,24,5,800,640),stops(18,20,5,800,640),
  stops(8,24,5,640,480),stops(13,24,5,640,480),
  stops(8,20,5,800,480),stops(14,20,3,800,-944),
}
local function current(p,i)
  return lifts[i][p.flags and p.flags[9+i] and 2 or 1]
end
local function contains(r,x,y)
  return x>=r.x and x<r.x+r.width and y>=r.y and y<r.y+r.height
end
local function control(r,x,y)
  return y==r.y and (x==r.x or x==r.x+r.width-1)
end

-- Retain signed sign heights and actor heights independently of the
-- shared map reader. In particular signs 12..15 and 24..25 share XY.
local function decode(field)
  local z=assert(field:zone("zone:97"))
  local r=Binary.reader(field.cart:member("a/1/2/5",z.events))
  assert(z.script==194 and r.u8(4)==26 and r.u8(5)==26)
  local data={actors={},signs={}}
  for i,s in ipairs(z.signs) do
    local h=r.s32(8+(i-1)*20+16)
    local id=math.floor(s.script/2)
    local deck
    if id==8 then deck=entry
    elseif lifts[id] then
      deck=lifts[id][h==lifts[id][1].level and 1 or 2]
    end
    assert(deck and deck.level==h and s.y==deck.y)
    assert(s.x==deck.x+(s.script%2)*(deck.width-1))
    data.signs[i]=h
  end
  for i,a in ipairs(z.list) do
    data.actors[a.id]=r.s32(8+26*20+(i-1)*36+32)/4096
  end
  return data
end
local function records(field)
  if field.liftRecords==nil then
    local ok,result=pcall(decode,field)
    field.liftRecords=ok and result or false
  end
  return field.liftRecords
end
function Lifts.available(field)
  if records(field) and require("src.core.game5.field.LiftView").load(field) then return true end
  return nil,Lifts.missing
end

function Lifts.platforms(_,p)
  if p.map=="zone:98" then return {lobby} end
  local out={}
  for i=1,6 do out[i]=current(p,i) end
  out[7]=entry
  return out
end

-- The bottom stop meets the staircase in block 524. Walkability below
-- the shaft is still determined by the map, including the leader's room.
function Lifts.tile(field,p,x,y)
  if not records(field) then return "wall" end
  for i=1,6 do
    local r=current(p,i)
    if r.level==p.liftHeight and contains(r,x,y) then
      if control(r,x,y) or i==6 and control(r,x,y-2) then return "wall" end
      return "floor"
    end
  end
  if p.liftHeight==-944 then
    if contains(lifts[6][2],x,y) or x<0 or y<0 or x>=32 or y>=32 then return "wall" end
    local block=field:block(524)
    if block and block.grid and block.r.u16(block.grid+(x+32*y)*8+6)%2==0 then return "floor" end
  else
    for _,r in ipairs(decks) do
      if r.level==p.liftHeight and contains(r,x,y) then
        if r==entry and control(r,x,y) then return "wall" end
        return "floor"
      end
    end
  end
  return "wall"
end

function Lifts.sign(field,p,x,y)
  local z=field:zone(p.map)
  if p.map=="zone:98" then
    for _,s in ipairs(z.signs) do if s.x==x and s.y==y then return s end end
    return
  end
  local data=records(field)
  if not data then return end
  for i,s in ipairs(z.signs) do
    if data.signs[i]==p.liftHeight and s.x==x and s.y==y then
      local r=s.script>=16 and entry or current(p,math.floor(s.script/2))
      -- A neighboring walkway may touch the back of a panel. Only a
      -- rider can operate it. Distant probes still need the panel for taps.
      if p.x and p.y and math.abs(p.x-x)+math.abs(p.y-y)==1 and not contains(r,p.x,p.y) then return end
      if r.level==p.liftHeight then return s end
    end
  end
end

-- Overlay 43 +0x49c/+0x594 carries actors standing on the moving
-- rectangle. A trainer's approach is stored separately from its spawn.
-- Match the spawn height to the stop pair so the entry deck above lift
-- four cannot accidentally acquire a rider from the lower walkway.
local function actorHeight(field,p,a)
  local data=records(field)
  if not data then return end
  local h=data.actors[a.id]
  local objects=p.services and p.services.objects and p.services.objects[p.map]
  local moved=objects and objects[a.id]
  if moved and a.trainer~=0 and moved.x and moved.y then
    for i,pair in ipairs(lifts) do
      if (pair[1].level==h or pair[2].level==h) and contains(pair[1],moved.x,moved.y) then
        return current(p,i).level,i
      end
    end
  end
  return h
end
function Lifts.visible(field,p,a)
  -- Model 185 marks control positions, including the two rear corner
  -- posts of the last lift. The moving rectangle owns their collision.
  if a.model==185 then return false end
  if a.id==0 then return p.liftHeight==-944 end
  return actorHeight(field,p,a)==p.liftHeight
end

function Lifts.ground(_,p,_,y)
  if p.liftHeight~=-944 then return p.liftHeight or 0 end
  -- Block 524's stair mesh runs from z=12 to z=18. Sample tile centers.
  return -992+8*math.max(0,math.min(6,y+0.5-12))
end
function Lifts.actorLevel(field,p,a,time)
  if p.map=="zone:97" and a.id~=0 then
    local h,i=actorHeight(field,p,a)
    if time and field.liftMotion and field.liftMotion.index==i then return Lifts.level(field,p,time) end
    if h then return h end
  end
  return Lifts.ground(field,p,a.x,a.y)
end
function Lifts.level(field,p,time)
  local motion=field.liftMotion
  if not motion then return Lifts.ground(field,p,p.x,p.y) end
  local t=math.max(0,math.min(1,(time-motion.start)/motion.duration))
  return motion.from+(motion.to-motion.from)*t
end

local function move(g,index,from,to,speed)
  local duration=math.abs(to-from)/speed/30
  g.field.liftMotion={index=index,from=from,to=to,start=g.time,duration=duration}
  Scenes.timed(g,"wipe",duration)
  g.field.liftMotion=nil
end
local function prepare(s,id,level)
  assert(s.zone.id==id and Lifts.available(s.g.field),Lifts.missing)
  s.arrival=level
end
local function transfer(s,id,index,r,approach)
  local mode,p=s:value(),s.g.player
  assert(s.zone.id==id and contains(r,p.x,p.y) and (mode==0 or mode==1),"invalid lift transfer")
  assert(Lifts.available(s.g.field))
  if mode==0 then
    assert(s.arrival==approach,"missing lift arrival")
    move(s.g,index,approach,r.level,2)
    s.arrival=nil
  else
    assert((p.liftHeight or 0)==r.level,"wrong transfer level")
    move(s.g,index,r.level,approach,2)
  end
end
function Lifts.install(C)
  -- Overlay 43 +0xbe8/+0x368 and lobby overlay 44 +0x2b0/+0xb0.
  -- The scripts own the warp and the initial switch flags.
  C[0x18a]=function(s) prepare(s,97,880) end
  C[0x18b]=function(s) prepare(s,98,-80) end
  C[0x191]=function(s) transfer(s,97,7,entry,880) end
  C[0x192]=function(s) transfer(s,98,1,lobby,-80) end
  C[0x190]=function(s)
    local i,g=s:value()+1,s.g
    assert(s.zone.id==97 and lifts[i],"unknown mine lift")
    assert(Lifts.available(g.field))
    local p=g.player
    local r=current(p,i)
    assert(p.liftHeight==r.level and contains(r,p.x,p.y),"not aboard this lift")
    local dest=lifts[i][r==lifts[i][1] and 2 or 1]
    -- Overlay 43 +0x2cc, +0x550. Script 194 commits the flag after
    -- the command returns. Saving during a script is already disabled.
    g.audio:effect(0x6ca)
    move(g,i,r.level,dest.level,i==6 and 8 or 4)
    p.liftHeight=dest.level
    g.audio:effect(0x6cb)
  end
end

return Lifts
