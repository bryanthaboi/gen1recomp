-- Item routines share the caller's temporary variables. Keep the cartridge
-- in charge of pocket selection, machine names, fanfares and message order.
local Binary=require("src.import.gen5.Binary")
local Inventory=require("src.core.game5.Inventory")
local Scenes=require("src.core.game5.Scenes")
local Lifecycle=require("src.core.game5.Lifecycle")
local Rewards={}

local function item(g,id)
  return assert(Inventory.info(g.cart,id),"invalid reward item")
end

local function amount(g,id,n,numbered)
  assert(n>=1 and n<=999,"invalid item quantity")
  if not numbered and n==1 then return g.text:get(54,id) end
  local name=g.text:get(n==1 and 279 or 280,id):gsub("{.-}","")
  if numbered and n>1 then return n.." "..name end
  return name
end

local function actorFlag(s,id)
  local a=s.object and s.object.id==id and s.object or s.zone.actors and s.zone.actors[id]
  assert(a and a.flag and a.flag>0,"missing pickup flag")
  return a.flag
end

-- Use Inventory's own capacity rules, including dedicated counters and
-- unique items. Writes during a probe stay on the two private tables.
local function fits(p,id,n)
  local bag=setmetatable({},{__index=p.inventory})
  local probe=setmetatable({inventory=bag},{__index=p})
  return Inventory.add(probe,id,n)
end

function Rewards.install(C)
  C[0x4e]=function(s)
    local slot,id,n,mode=s:byte(),s:value(),s:value(),s:byte()
    assert(mode<=1,"unsupported quantity format")
    s.slots[slot]=amount(s.g,id,n,mode==1)
  end
  C[0x4f]=function(s)
    local slot,id=s:byte(),s:value()
    assert(item(s.g,id).machine,"missing machine")
    s.slots[slot]=s.g.text:get(54,id)
  end
  C[0x52]=function(s)
    local slot,pocket=s:byte(),s:value()
    s.slots[slot]=s.g.text:get(55,pocket)
  end
  C[0x6a]=function(s)
    local id,dest=s:value(),s:word()
    s:write(dest,actorFlag(s,id))
  end
  C[0xb5]=function(s)
    local id,n,dest=s:value(),s:value(),s:word()
    s:write(dest,Inventory.add(s.g.player,id,n) and 1 or 0)
  end
  C[0xb7]=function(s)
    local id,n,dest=s:value(),s:value(),s:word()
    s:write(dest,fits(s.g.player,id,n) and 1 or 0)
  end
  C[0xba]=function(s)
    local id,dest=s:value(),s:word()
    s:write(dest,item(s.g,id).machine and 1 or 0)
  end
  C[0xbb]=function(s)
    local id,dest=s:value(),s:word()
    s:write(dest,item(s.g,id).pocket)
  end
  C[0xcc]=function(s) s:write(s:word(),s.bank) end
  C[0x240]=function(s)
    local id=s:value()
    assert(item(s.g,id).pocket==4,"invalid key item")
    Scenes.receive(s.g,id)
  end
end

local function giftLine(s,slot)
  local text=s.g.text:get(s:read(0x8006),s:read(slot),true)
  text=text:gsub("{be01:0}","\f"):gsub("{be00:0}","\n")
  assert(not text:find("{%x+:"),"unsupported gift message token")
  s.g:say(text)
end

-- Member 862 entry 1 reads its dialogue from the original map's bank.
local function gift(s)
  local g=s.g
  local p,flag=g.player,s:read(0x8002)
  assert(flag>0,"missing gift flag")
  local potion=s.member==634 and s.entry==2 and flag==0x84
  g.audio:effect(1351)
  if p.flags[flag] or potion and p.potionGift then return giftLine(s,0x8005) end
  giftLine(s,0x8003)
  local id,n=s:read(0x8000),s:read(0x8001)
  assert(n>=1 and n<=999,"invalid gift quantity")
  local before=Inventory.count(p,id)
  s:common(862,6,283)
  if Inventory.count(p,id)~=before+n then return end
  giftLine(s,0x8004)
  Lifecycle.setFlag(g,flag,true)
  if potion then p.potionGift=true end
end

local function system(g,index,slots)
  local line=g.text:get(283,index,true):gsub("{ff00:%d+}","")
  line=line:gsub("{%x+:(%d+)}",function(n)
    return assert(slots[tonumber(n)],"missing pickup message slot")
  end)
  g.speaker="system"
  g:say(line)
  g.speaker=nil
end

-- Overlay 21 +0x1be3c. The pickup pose only plays on foot.
function Rewards.onFoot(p)
  local services=p.services or {}
  return not (p.cycling or services.surf==p.map or services.dive)
end

-- An earlier script can leave a pose that still holds the item.
local function conceal(g,object)
  local pose=g.field:pose(g.player)
  for _,actor in ipairs(pose and pose.list or {}) do
    if object and actor.id==object.id then actor.hidden=true end
  end
end

local function pickup(s,id,n,flag,visible)
  local g=s.g
  local p=g.player
  assert(flag>0 and n>=1 and n<=999,"invalid pickup")
  if p.flags[flag] then return end
  local info=item(g,id)
  if visible then g.audio:effect(1351) end
  s:write(0x8008,id)
  s:write(0x8009,n)
  local ok=Inventory.add(p,id,n)
  if ok then
    Lifecycle.setFlag(g,flag,true)
    if visible then conceal(g,s.object) end
  end
  if ok or visible then s:common(862,9,283) end
  -- Common events 2809 and 2810 raise the item and put it away.
  local pose=ok and visible and Rewards.onFoot(p)
  if pose then s:common(862,10,283) end
  if not ok then
    Scenes.waitFanfare(g)
    system(g,8,{[0]=amount(g,id,2,false)})
    s:write(0x8010,0)
    return
  end
  if info.machine then
    system(g,6,{[0]=p.name,g.text:get(54,id),g.text:get(203,info.machine)})
  else
    system(g,5,{[0]=p.name,amount(g,id,n,true)})
  end
  Scenes.waitFanfare(g)
  if pose then s:common(862,11,283) end
  system(g,11,{[0]=p.name,amount(g,id,n,false),g.text:get(55,info.pocket)})
  s:write(0x8010,1)
end

-- Visible objects use a conventional offset table with a sentinel.
-- The hidden sign table instead ends immediately at the first record.
local function record(s,member,index,base,stride)
  local r=Binary.reader(s.g.cart:member("a/0/5/7",member))
  local pos=4*index
  local at=pos+4+r.s32(pos)
  assert(at==base+index*stride and r.u16(at)==0x2e,"invalid pickup entry")
  return r,at
end

function Rewards.owns(id)
  return id==0xaf0 or id==0xafb or id>=7000 and id<=7305 or id>=8000 and id<=8176
end

function Rewards.hiddenFlag(cart,id)
  local r,at=record({g={cart=cart}},865,id-8000,0x2c4,30)
  return r.u16(at+2+2*6+4)
end

function Rewards.holds(cart,id)
  local s={g={cart=cart}}
  if id<8000 then
    local r,a=record(s,864,id-7000,0x4ce,26)
    return r.u16(a+6),r.u16(a+12)
  end
  local r,a=record(s,865,id-8000,0x2c4,30)
  return r.u16(a+6),r.u16(a+12)
end

function Rewards.run(s,id)
  if id==0xaf0 then
    gift(s)
  elseif id==0xafb then
    pickup(s,s:read(0x8000),s:read(0x8001),s:read(0x8002),false)
  elseif id>=7000 and id<=7305 then
    local r,a=record(s,864,id-7000,0x4ce,26)
    assert(r.u16(a+2)==0x28 and r.u16(a+4)==0x800c
      and r.u16(a+8)==0x28 and r.u16(a+10)==0x800d
      and r.u16(a+14)==4 and a+20+r.s32(a+16)==0x23e2
      and r.u16(a+20)==0x30 and r.u16(a+22)==0x2f and r.u16(a+24)==2,
      "unknown visible pickup format")
    pickup(s,r.u16(a+6),r.u16(a+12),actorFlag(s,s:read(0x8011)),true)
    -- The record ends with 0x30, which releases the actors.
    s.g.field:clearAnimation()
  elseif id>=8000 and id<=8176 then
    local r,a=record(s,865,id-8000,0x2c4,30)
    for i=0,2 do
      local at=a+2+i*6
      assert(r.u16(at)==0x2a and r.u16(at+2)==0x8000+i
        and r.u16(at+4)<0x4000,"unknown hidden pickup operand")
      s:write(0x8000+i,r.u16(at+4))
    end
    assert(r.u16(a+20)==0x1c and r.u16(a+22)==0xafb and r.u16(a+24)==0x30
      and r.u16(a+26)==0x2f and r.u16(a+28)==2,"unknown hidden pickup format")
    return Rewards.run(s,0xafb)
  else return nil end
  return true
end

return Rewards
