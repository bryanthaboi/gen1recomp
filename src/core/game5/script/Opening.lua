-- Shared boundary between the staged opening and cartridge field events.
-- Schema-1 saves only store the stage, so fill absent values at the same
-- boundaries. Never reset a variable advanced by a later cartridge event.
local Binary=require("src.import.gen5.Binary")
local Opening = {}
local starter = {[495]=0,[498]=1,[501]=2}

-- Only reconstruct initial hide flags with a known reveal point.
-- Member 866 sets these before play. The destination scripts own all
-- changes from the first reveal onward, including an absent flag.
local visitors={
  ["zone:107"]={flag=804,var=0x4099,reveal=2}, -- 216 e5, then 214 e13
  ["zone:214"]={flag=759,var=0x40cf,reveal=1}, -- 428 e4
  ["zone:254"]={flag=838,var=0x40a4,reveal=1}, -- 866 +0x226, then 508 e12
  ["zone:264"]={flag=601,var=0x40a5,reveal=1}, -- 528 e1
  ["zone:277"]={flag=803,var=0x40dc,reveal=1}, -- 554 e1
  ["zone:278"]={flag=617,var=0x40b6,reveal=5}, -- 556 e15
  ["zone:342"]={flag=780,var=0x40d2,reveal=1}, -- 866 +0x475, then 684 e4
  ["zone:355"]={flag=594,var=0x40b8,reveal=4}, -- 866 +0x108, then 710 e1
}
local function initialVisitor(p,v)
  if v and (p.vars[v.var] or 0)<v.reveal and p.flags[v.flag]==nil then
    p.flags[v.flag]=true
  end
end

local function throneRoom(p)
  -- The two actors are revealed separately during entry 3. From stage
  -- two onward only the event's capture and battle results control them.
  if (p.vars[0x40b6] or 0)<2 then
    for _,flag in ipairs({660,661}) do
      if p.flags[flag]==nil then p.flags[flag]=true end
    end
  end
end

-- In member 388 the covered cave entrance moves two tiles north until
-- the web is removed. Reconstruct the same warp on Continue without
-- applying the setup script to the shared map records.
function Opening.warp(p,z,i)
  local warp=z.warps[i]
  if z.id==194 and i==0 and warp and (not p.vars or (p.vars[0x409a] or 0)<2) then
    return setmetatable({x=107,y=337},{__index=warp})
  end
  return warp
end

-- Check collision against the same placement that the arrival script
-- will apply. Only project the verified conditional move. Other actors
-- remain solid and no cached event or player data changes during a probe.
function Opening.landing(field,landing,z)
  if z.id~=62 or not landing.vars or landing.vars[0x4089]~=2 then return landing end
  local r=Binary.reader(field.cart:member("a/0/5/7",z.script))
  local at=84+r.s32(80) -- entry 21
  for i,word in ipairs({9,0x4089,8,2,0x11,1,0x1f}) do
    if r.u16(at+2*i-2)~=word then return landing end
  end
  if r.u8(at+14)~=255 or r.s32(at+15)~=12 or r.u16(at+19)~=0x6d then return landing end
  local id,x,y=r.u16(at+21),r.u16(at+23),r.u16(at+27)
  local objects=landing.services and landing.services.objects or {}
  local actors=setmetatable({[id]={x=x,y=y}},{__index=objects[landing.map]})
  local projected=setmetatable({[landing.map]=actors},{__index=objects})
  local services=setmetatable({objects=projected},{__index=landing.services})
  return setmetatable({services=services},{__index=landing})
end

-- Member 82 e6 starts actor 10 at (9,12). Only the ordinary entrance
-- moves him onto the recovery tile. Discard that exact previous visit's
-- pose before a recovery visit, leaving all other actors and poses intact.
local function returning(p)
  if p.map~="zone:41" or p.x~=7 or p.y~=12 or p.flags and p.flags[0x169] then return end
  local objects=p.services and p.services.objects
  local actors=objects and objects[p.map]
  local a=actors and actors[10]
  if a and a.x==7 and a.y==12 and a.dir=="up" and not a.rail and not a.cut and not a.sunk then
    return actors
  end
end

function Opening.recovery(p)
  local actors=returning(p)
  if not actors then return p end
  local projected={}
  for id,a in pairs(actors) do if id~=10 then projected[id]=a end end
  local objects=setmetatable({[p.map]=projected},{__index=p.services.objects})
  local services=setmetatable({objects=objects},{__index=p.services})
  return setmetatable({services=services},{__index=p})
end

function Opening.resetRecovery(p)
  local actors=returning(p)
  if actors then actors[10]=nil end
end

-- Position validation runs before restore. Older profiles recorded the
-- DA operands from member 228 +0x14a without the resulting map variable.
function Opening.towerSelector(p)
  local current=p.vars and p.vars[0x4035]
  if current~=nil then return current end
  local setting=type(p.fieldSettings)=="table" and p.fieldSettings[4]
  if type(setting)~="table" or setting.scope~=1 then return end
  if setting.value==1 then return 0x316 end
end

-- Member 310 entry 21 clears these two flags after the battle and sets
-- them again before leaving. Neither actor occupies the approach while
-- the pursuit is pending. Old saves can lack their initial hide flags.
function Opening.restore(p)
  if p.vars[0x4035]==nil then p.vars[0x4035]=Opening.towerSelector(p) end
  -- The visit to Bianca follows town entry 16, which advances 407f.
  -- Earlier profiles retained the prior value and replayed that visit.
  if p.stage>=3 and p.vars[0x407f]==1 then p.vars[0x407f]=2 end
  if p.stage>=5 and p.map=="zone:155" and (p.vars[0x40aa] or 0)<4 then
    for _,flag in ipairs({0x227,0x27c}) do
      if p.flags[flag]==nil then p.flags[flag]=true end
    end
  end
  if p.stage>=5 then initialVisitor(p,visitors[p.map]) end
  if p.stage>=5 and p.map=="zone:278" then throneRoom(p) end
  return p
end

-- Member 866 entry 1 calls this list of hide flags before play.
-- Member 792 entry 1 clears 0x97e.
function Opening.begin(p,cart)
  p.vars,p.flags=p.vars or {},p.flags or {}
  local r=Binary.reader(cart:member("a/0/5/7",866))
  assert(r.u16(14)==0x04,"unknown setup script")
  local at=20+r.s32(16)
  while r.u16(at)~=0x05 do
    local op,id=r.u16(at),r.u16(at+2)
    if op==0x23 then
      if p.flags[id]==nil then p.flags[id]=true end
      at=at+4
    else
      assert(op==0x28,"unknown setup command")
      if p.vars[id]==nil then p.vars[id]=r.u16(at+4) end
      at=at+6
    end
  end
  if p.stage>=4 then p.flags[0x97e]=nil end
  return Opening.sync(p)
end

function Opening.sync(p)
  p.vars,p.flags=p.vars or {},p.flags or {}
  local function init(id,value)
    if p.vars[id]==nil then p.vars[id]=value end
  end
  local function set(...)
    for i=1,select("#",...) do
      local id=select(i,...)
      if p.flags[id]==nil then p.flags[id]=true end
    end
  end
  if p.stage>=1 then -- bedroom, member 782
    for _,v in pairs(visitors) do initialVisitor(p,v) end
    throneRoom(p)
    init(0x4030,starter[p.starter])
    init(0x4081,2)
    set(0x961,0x1f4,0x1f5,0x2a8)
  end
  if p.stage>=2 then -- home, member 780
    init(0x4085,1)
    init(0x407f,1)
    set(0x217)
  end
  if p.stage>=3 then -- member 784
    init(0x4078,1)
    set(0x200)
  end
  if p.stage>=4 then -- lab, member 792
    init(0x4079,1)
    set(0x962,0x1f9,0x1fa,0x1fb)
    if p.townMap then set(0x2a7,0x201,0x202) end
    local progress=p.stage>=5 and 3 or p.townMap and 2 or 1
    if (p.vars[0x4080] or 0)<progress then p.vars[0x4080]=progress end
  end
  if p.stage>=5 then -- Route 1, member 634
    init(0x407c,1)
    set(0x1fc)
    if (p.vars[0x40aa] or 0)<4 then set(0x227,0x27c) end
    if not p.flags[0x21a] then set(0x21b) end
    if (p.vars[0x4082] or 0)<5 then set(0x212) end
    if (p.vars[0x4088] or 0)==0 then set(0x21c) end
  end
  return Opening.restore(p)
end
return Opening
