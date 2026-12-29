-- First clear resources only. The event owns playback order and the save.
local Binary = require("src.import.gen5.Binary")
local Graphics = require("src.import.gen5.Graphics")
local Art = require("src.core.game4.UiArt")
local Nitro = require("src.core.game4.Nitro")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Text = require("src.core.game5.Text")
local Font = require("src.core.game5.Font")
local Credits = {missing="Missing or damaged credits data. Please re-import Black."}

-- Overlay 181 +0x764 reads member 1. The dispatch table at +0x1630
-- indexes 16-byte commands. The two rows after stop are indirect targets.
local commands = {[0]=true,true,true,true,true,true,[7]=true,[9]=true,[10]=true}
local alignment = {[0]="left","right","center"}
local function timeline(cart,bytes)
  local r,text = Binary.reader(bytes),Text.new(cart)
  assert(r.size==432*16 and text:bank(177).u16(2)==401)
  local rows,nextId = {},0
  for i=0,431 do
    local k=i*16
    local op,id = r.u8(k+6),r.u32(k)
    local row = {op=op,param=r.u8(k+7),value=r.u16(k+4)}
    assert(commands[op] and (op==5)==(i==429))
    assert(row.param==0 or op==9 or op==10)
    if op==9 then assert(row.param>=1 and row.param<=6 and row.value>0) end
    if op==10 then assert(i==424 and row.param==6) end
    if id~=65535 then
      assert((op==0 or op==1) and id==nextId and id<345)
      nextId = nextId+1
      row.id,row.text = id,text:get(177,id)
      row.color,row.font = r.u8(k+8),r.u8(k+9)*2
      row.align = assert(alignment[r.u16(k+10)])
      row.x = r.s16(k+12)+r.s16(k+14)
      assert(row.x>=0 and row.x<=256 and row.color<=1 and row.font<=2)
    else
      assert(op~=1)
    end
    rows[i]=row
  end
  assert(nextId==345 and rows[424].op==10 and rows[430].id==343 and rows[431].id==344)
  -- The indirect row selects the edition's name immediately before the developer credit.
  if cart.version=="white" then rows[424].param=rows[424].param+1 end
  return rows
end

local function vector(r,k)
  local v = {}
  for i=1,3 do v[i]=r.s32(k+(i-1)*4)/4096 end
  return v
end

local function cameras(tables)
  local poses,colors = Binary.reader(tables.member(0)),Binary.reader(tables.member(1))
  assert(poses.size==168 and colors.size==4)
  local out = {}
  for i=0,6 do
    local eye,target = vector(poses,i*24),vector(poses,i*24+12)
    assert(eye[1]~=target[1] or eye[2]~=target[2] or eye[3]~=target[3])
    out[i]={eye=eye,target=target}
  end
  return out,{[0]=colors.u16(0),colors.u16(2)}
end

local function object(archive,modelId,jointId,frames,patternId,colorId,uvId)
  local bytes=archive.member(modelId)
  local set=Nitro.textures(bytes)
  local model=Model.new(bytes,set)
  local joints=Joints.new(archive.member(jointId))
  assert(joints.count==model.count and joints.frames==frames and #model:skin()>0)
  local function clip(id,decode)
    if not id then return end
    local result=decode(archive.member(id))
    assert(result.frames==frames)
    return result
  end
  return {model=model,textures=set,joints=joints,pattern=clip(patternId,Materials.texturePattern),
    color=clip(colorId,Materials.colorAnimation),uv=clip(uvId,Materials.textureAnimation)}
end

-- Overlay 203 scene 7 (Black, Zekrom) and scene 8 (White, Reshiram).
-- The object list is at +0x29f4/+0x2a0c and camera at +0x3428/+0x34d0.
local function demo(cart)
  local white=cart.version=="white"
  local archive=cart:archive("a/1/6/0")
  local frames=white and 421 or 361
  local camera=Binary.reader(archive.member(white and 58 or 45))
  assert(camera.size==8+frames*24 and camera.u32(0)==frames and camera.u32(4)==0x10100)
  for k=8,camera.size-4,4 do assert(math.floor(camera.u32(k)/8388608)%256~=255) end
  -- +0x3f98 (Black) / +0x4128 (White), type 1 rows in sample order.
  if white then
    return {camera=camera,frames=frames,music=1172,fadeWhite=true,fadeEnd=390,fadeMusic=25,
      effects={
        {5,2053,30,-100}, {31,2052,30,-100}, {65,2053,30,-100},
        {103,2052,30,-100}, {139,2053,30,-100}, {185,2042,127,0},
        {220,2055,127,0}, {223,2043,100,-200}, {295,2056,30,200},
      },
      objects={
        object(archive,52,50,frames,nil,51,nil),
        object(archive,55,53,frames,57,54,56),
        object(archive,61,59,frames,nil,60,62),
      }}
  end
  return {camera=camera,frames=frames,music=1171,fadeWhite=false,fadeEnd=330,fadeMusic=30,
    effects={
      {1,1818,10,0}, {205,2021,127,0}, {210,2023,127,0}, {215,2021,127,0}, {250,2038,127,0},
    },
    objects={
      object(archive,38,36,frames,nil,37,39),
      object(archive,42,40,frames,44,41,43),
      object(archive,48,46,frames,nil,47,49),
    }}
end

-- Validate both screens before playback without allocating GPU objects.
local function screen(cart,path,tiles,map,palette)
  local graphics=Graphics.ncgr(Art.member(cart,path,tiles))
  local colors=Graphics.nclr(Art.member(cart,path,palette))
  local sections,r=Binary.sections(Art.member(cart,path,map),"RCSN")
  local at=sections.NRCS.dataOffset
  assert(r.u16(at)==256 and r.u16(at+2)>=192 and colors.colorCount==256)
  for k=at+12,at+12+1535,2 do assert(r.u16(k)%1024<graphics.tileCount) end
end

local function decode(cart)
  local white=cart.version=="white"
  local archive=cart:archive("a/2/2/0")
  assert(archive.count==13)
  -- a/2/2/0[6..8] is staffroll_b (Black, Zekrom); [9..11] is staffroll_w (White, Reshiram).
  local first=white and 9 or 6
  local resources=object(archive,first,first+1,240,first+2)
  resources.music=1016
  resources.rows=timeline(cart,archive.member(1))
  resources.fonts={[0]=Font.new(cart,0),[2]=Font.new(cart,2)}
  resources.palette=archive.member(12)
  assert(Graphics.nclr(resources.palette).colorCount==256)
  resources.cameras,resources.colors=cameras(cart:archive("credits_tables"))
  resources.demo=demo(cart)
  screen(cart,"a/0/2/6",0,1,2)
  screen(cart,"a/2/2/0",3,5,2)
  return resources
end

function Credits.load(cart)
  local ok,resources=pcall(decode,cart)
  if not ok then
    return nil,cart and cart.version=="white"
      and "Missing or damaged credits data. Please re-import White." or Credits.missing
  end
  return resources
end

return Credits
