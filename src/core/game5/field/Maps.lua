-- The zone table links to matrices, event files and area texture sets.
-- Cell coordinates are shared by rendering and collision. A matrix with a
-- second plane assigns ownership per cell, including scenery-only cells.
local Binary = require("src.import.gen5.Binary")
local Maps = {}
local floor = math.floor
local directions = {"up","down","left","right"}
local aliases = {[391]="bedroom",[390]="home",[392]="bianca",[396]="lab",[389]="town",[317]="route"}

local function signed(byte) return byte<128 and byte or byte-256 end

function Maps.init(field,cart)
  local headers = Binary.reader(cart:member("a/0/1/2",0))
  assert(headers.size%48==0 and headers.size>0 and headers.size<=48*4096,"Invalid Black zone table")
  field.headers,field.zoneCount = headers,headers.size/48
  field.byZone,field.ids,field.matrices,field.models = {},{},{},{}
  field.solids = {}
  for id=0,field.zoneCount-1 do
    local name = aliases[id] or "zone:"..id
    field.byZone[id],field.ids[name] = name,id
  end
  local models = Binary.reader(cart:member("a/0/4/8",0))
  local count = models.u32(0)
  assert(count<=4096 and 4+count*28<=models.size,"Invalid Black actor table")
  for i=0,count-1 do
    local at = 4+i*28
    local id,class = models.u16(at),models.u8(at+2)
    field.models[id] = models.u16(at+16)
    if class==2 then
      field.solids[id]={width=models.u8(at+11),depth=models.u8(at+12),
        x=signed(models.u8(at+13)),y=signed(models.u8(at+14)),z=signed(models.u8(at+15))}
    end
  end
  field.indoorBase = 2+4*cart:archive("a/2/2/9").count
end

local function matrix(field,id)
  if field.matrices[id] then return field.matrices[id] end
  local r = Binary.reader(field.cart:member("a/0/0/9",id))
  local mode,w,h = r.u32(0),r.u16(4),r.u16(6)
  assert(mode<=1 and w>0 and h>0 and w<=256 and h<=256,"Invalid Black map matrix")
  r.bounds(8,w*h*4*(mode+1))
  local m = {width=w,height=h,r=r,owners=mode==1 and 8+w*h*4 or nil}
  field.matrices[id] = m
  return m
end

-- pokeblack/asm/overlay_010_02155160.s:47624
Maps.switches = {[0]={0x4031,0x1220},{0x4032,0x224},{0x4033,0x206},{0x4034,0x1209},{0x4035,0x316},
  {0x4036,0x1227},{0x4037,0x830},{0x4038,0x408},{0x4039,0x120},{0x403a,0x1028}}

-- pokeblack/asm/overlay_010_02155160.s:10878
-- Older saves recorded the setting without its variable, and the bedroom
-- battle (option 6) only as the story stage.
function Maps.switched(p,option)
  local row=Maps.switches[option]
  if not row or not p then return false end
  local value=p.vars and p.vars[row[1]]
  if value~=nil then return value==row[2] end
  local setting=type(p.fieldSettings)=="table" and p.fieldSettings[option]
  if option==6 and not setting then return (p.stage or 0)>0 end
  return type(setting)=="table" and setting.scope==1 and setting.value==1
end

local function replacements(field)
  if field.replacements then return field.replacements end
  local out={}
  local r=Binary.reader(field.cart:member("a/0/1/0",0))
  assert(r.size>0 and r.size%16==0,"Invalid map replacement table")
  for at=0,r.size-16,16 do
    local id,row=r.u16(at),{whole=r.u8(at+2)==1,kind=r.u8(at+3)}
    assert(r.u8(at+2)<=1 and row.kind<=12,"Invalid map replacement")
    for i=0,4 do row[i]=r.u16(at+4+i*2) end
    out[id]=out[id] or {}
    table.insert(out[id],row)
  end
  field.replacements=out
  return out
end

-- pokeblack/asm/overlay_010_02155160.s:10778
local function pick(z,row,season,p)
  local kind,index=row.kind,nil
  if kind==0 then index=(season or 1)-1
  elseif kind==1 then index=z.white and 1 or 0
  elseif kind==2 then index=z.white and (season or 1) or 0
  else index=Maps.switched(p,kind-3) and 1 or 0 end
  return row[index]
end

-- pokeblack/asm/overlay_010_02155160.s:10499
function Maps.cell(z,cx,cy,season,p)
  local m,rows = z.matrix,z.replacements
  if rows then
    for i=1,#rows do
      if rows[i].whole then m=z.layouts[pick(z,rows[i],season,p)] or m end
    end
  end
  if cx<0 or cy<0 or cx>=m.width or cy>=m.height then return end
  local offset = (cx+cy*m.width)*4
  local id = m.r.u32(8+offset)
  if id==0xffffffff then return end
  if rows then
    for i=1,#rows do
      if not rows[i].whole and rows[i][0]==id then id=pick(z,rows[i],season,p) end
    end
  end
  return id,m.owners and m.r.u32(m.owners+offset) or z.id
end

-- The log model spans six tiles on the second collision plane. Derive
-- its endpoints from the same local transform used to place the model.
local function logs(r,props,grid,upper)
  local tiles={}
  for i=1,r.u32(props) do
    local at=props+4+(i-1)*16
    local angle=r.u16(at+12)
    if r.u8(at+14)*256+r.u8(at+15)==23 and angle%16384==0 then
      local stride=angle%32768==0 and 1 or 32
      local x=15.5+r.s32(at)/65536
      local y=15.5-r.s32(at+8)/65536
      local first=x+y*32-2.5*stride
      local last=first+5*stride
      if first%1==0 and first>=0 and last<1024 and (stride==32 or first%32<=26) then
        local height=r.u32(upper+first*8)
        local valid=height~=0 and r.u32(grid+first*8)==height and r.u32(grid+last*8)==height
        for pos=first,last,stride do
          if r.u32(upper+pos*8)~=height then valid=false end
        end
        if valid then
          local log={first=first,last=last,stride=stride,height=height}
          for pos=first,last,stride do tiles[pos]=log end
        end
      end
    end
  end
  return tiles
end

-- The two level walkways in forest block 290 share a lower water grid.
-- Match each span to the dry approaches on both banks. The divider has
-- no such approaches and is solid on the upper grid as well.
local function decks(r,grid,upper)
  local tiles={}
  for _,x in ipairs({7,8,11,12}) do
    local first=16*32+x
    local valid=true
    for row=0,7 do
      local offset=(first+row*32)*8+4
      local bank=row<2 or row>=6
      if r.u16(upper+offset)~=0 or r.u16(upper+offset+2)~=128
        or bank and (r.u16(grid+offset)~=3 or r.u16(grid+offset+2)~=128) then
        valid=false
        break
      end
    end
    if valid then
      for row=0,7 do tiles[first+row*32]=row>=2 and row<6 end
    end
  end
  return tiles
end

function Maps.block(cart,index)
  return Maps.parse(cart:member("a/0/0/8",index),index)
end

function Maps.parse(bytes,index)
  local r = Binary.reader(bytes)
  local kind,count = r.sub(0,2),r.u16(2)
  assert(kind=="WB" and count==3 or kind=="GC" and count==4 or kind=="NG" and count==2,
    "Invalid Black map block")
  local grid,width,height
  if count>2 then
    local at = r.u32(8)
    width,height=r.u16(at),r.u16(at+2)
    assert(width==height and (width==32 or kind=="WB" and width==64)
      and at+4+width*height*8<=r.u32(12),"Invalid Black tile grid")
    grid = at+4
  end
  local props = r.u32(4*count)
  r.bounds(props+4,r.u32(props)*16)
  local block={r=r,index=index,grid=grid,props=props,width=width,height=height}
  if kind=="GC" then
    local at=r.u32(12)
    if at+8196<=props and r.u16(at)==32 and r.u16(at+2)==32 then
      block.upper=at+4
      block.logs=logs(r,props,grid,block.upper)
      if index==290 then block.decks=decks(r,grid,block.upper) end
    end
  end
  return block
end

-- Event IDs and warp anchors are zero-based. Retain the record order for
-- overlapping interaction targets. The trailing object data is optional.
-- Coordinate type 1 packs a rail index, distance and signed lateral lane.
local function railPosition(obj,r,at)
  obj.rail,obj.x,obj.y=r.u16(at),r.u16(at+2),r.s16(at+4)
end

function Maps.zone(field,id)
  local h,base = field.headers,id*48
  local area = h.u16(base+2)
  local encounter = h.u16(base+20)
  local z = {id=id,area=area,indoor=area>=field.indoorBase,
    matrix=matrix(field,h.u16(base+4)),script=h.u16(base+6),init=h.u16(base+8),
    text=h.u16(base+10),music=h.u16(base+12),songs={},place=h.u8(base+26),parent=h.u16(base+24),weather=h.u16(base+28)%64,
    background=floor(h.u16(base+30)/32)%32,
    cycling=floor(h.u16(base+30)/1024)%2==1,
    escape=floor(h.u16(base+30)/4096)%2==1,fly=floor(h.u16(base+30)/8192)%2==1,
    rideMusic=floor(h.u16(base+30)/16384)%2==1,
    encounter=encounter~=65535 and encounter or nil,events=h.u16(base+22),
    x=h.u32(base+36),startHeight=h.u32(base+40),y=h.u32(base+44),
    actors={},list={},warps={},signs={},triggers={},stages={}}
  local own=field.cart.words and field.cart.words.mapWeather
  z.weather=own and own[id] or z.weather
  z.white=field.cart.version=="white"
  z.replacements=replacements(field)[h.u16(base+4)]
  for _,row in ipairs(z.replacements or {}) do
    if row.whole then
      z.layouts=z.layouts or {}
      for i=0,4 do
        if row[i]~=0 and row[i]~=0xffff then z.layouts[row[i]]=matrix(field,row[i]) end
      end
    end
  end
  for season=1,4 do z.songs[season]=h.u16(base+10+2*season) end
  local r = Binary.reader(field.cart:member("a/1/2/5",z.events))
  local length = 4+r.u8(4)*20+r.u8(5)*36+r.u8(6)*20+r.u8(7)*22
  assert(r.u32(0)==length and length+4<=r.size,"Invalid Black event table")
  local at = 8
  for i=1,r.u8(4) do
    z.signs[i] = {id=i-1,kind="sign",script=r.u16(at),type=r.u16(at+2),
      facing=r.u16(at+4),x=r.u32(at+8),y=r.u32(at+12)}
    if r.u16(at+6)==1 then railPosition(z.signs[i],r,at+8) end
    at = at+20
  end
  for i=1,r.u8(5) do
    local key,model = r.u16(at),r.u16(at+2)
    local obj = {id=key,kind="actor",model=model,texture=field.models[model],lift=0,
      movement=r.u16(at+4),sight=r.u16(at+14),params={r.u16(at+14),r.u16(at+16),r.u16(at+18)},trainer=r.u16(at+6),flag=r.u16(at+8),script=r.u16(at+10),
      rangeX=r.s16(at+20),rangeY=r.s16(at+22),
      dir=directions[r.u16(at+12)+1] or "down",x=r.u16(at+28),y=r.u16(at+30)}
    if r.u16(at+24)==0 then obj.altitude=r.s32(at+32)/65536 end
    if r.u16(at+24)==1 then railPosition(obj,r,at+28) end
    z.actors[key],z.list[i] = obj,obj
    at = at+36
  end
  z.warpCount = r.u8(6)
  for i=0,z.warpCount-1 do
    z.warps[i] = {zone=r.u16(at),anchor=r.u16(at+2),dir=directions[r.u8(at+4)],
      type=r.u8(at+5),x=floor(r.u16(at+8)/16),y=floor(r.u16(at+12)/16),
      width=r.u16(at+14),height=r.u16(at+16)}
    if r.u16(at+6)==1 then railPosition(z.warps[i],r,at+8) end
    at = at+20
  end
  -- Both cartridges store the Black City destination in the Route 14
  -- and Route 15 gates. White Forest has matching north and west anchors.
  if field.cart.version=="white" and (id==375 or id==379) then
    z.place=113 -- White Gate
    for i=0,z.warpCount-1 do
      local w=z.warps[i]
      if w.zone==0 then w.zone=424 end
    end
  end
  for i=1,r.u8(7) do
    z.triggers[i] = {id=i-1,script=r.u16(at),value=r.u16(at+2),var=r.u16(at+4),facing=r.u16(at+6),
      x=r.u16(at+10),y=r.u16(at+12),width=r.u16(at+14),height=r.u16(at+16)}
    if r.u16(at+8)==1 then
      railPosition(z.triggers[i],r,at+10)
      z.triggers[i].width,z.triggers[i].height=r.u16(at+16),r.u16(at+18)
    end
    at = at+22
  end
  return z
end

return Maps
