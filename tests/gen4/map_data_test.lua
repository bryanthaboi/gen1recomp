-- The tables written down in the port against the same tables in the player's
-- own cartridge: map headers, sprites, hidden items and Fly spots. Then what
-- the Pokégear makes of them on every map.
local T=require("tests.harness").suite("HeartGold map data")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Binary=require("src.import.gen5.Binary")
local Overlay=require("src.import.gen4.Overlay")
local Maps=require("src.core.game4.Maps")
local Actors=require("src.core.game4.Actors")
local Hidden=require("src.core.game4.field.HiddenItems")
local Spawns=require("src.core.game4.field.Spawns")
local Gear=require("src.core.game4.Gear")
local file=assert(io.open(rom,"rb"))
local data=file:read("*a")
file:close()
local cart=require("src.import.gen4.Cart").open(data)
local floor=math.floor

-- The main program is packed like an overlay, but is larger than any.
for i=1,10 do
  if debug.getupvalue(Overlay.unpack,i)=="limit" then debug.setupvalue(Overlay.unpack,i,2^21) end
end
local head=Binary.reader(data:sub(1,512))
local main=Overlay.unpack(data:sub(head.u32(0x20)+1,head.u32(0x20)+head.u32(0x2C)))
local r=Binary.reader(main)
local function word(...)
  local out={}
  for i,n in ipairs({...}) do out[i]=string.char(n%256,floor(n/256)) end
  return table.concat(out)
end
local function find(bytes,row,name)
  local at=bytes:find(row,1,true)
  T.check(at and not bytes:find(row,at+1,true),"one table of "..name)
  return assert(at)-1
end
local function bits(value,from,count) return floor(value/2^from)%2^count end

-- MapHeader in map_header.h, 24 bytes for each of the 540 maps.
local lab=Maps.all[62]
local headers=find(main,word(lab.matrix,lab.script,lab.header,lab.message,lab.music,lab.music,lab.events),"map headers")-4-62*24
local wrong,maps={},0
for id,row in pairs(Maps.all) do
  local at=headers+id*24
  local place,label,rest=r.u16(at+2),r.u16(at+18),r.u32(at+20)
  local land,follow=r.u8(at),bits(rest,18,2)
  local want={land=land~=255 and land,area=r.u8(at+1),worldX=bits(place,4,6),worldY=bits(place,10,6),
    matrix=r.u16(at+4),script=r.u16(at+6),header=r.u16(at+8),message=r.u16(at+10),music=r.u16(at+12),
    events=r.u16(at+16),section=bits(label,0,8),icon=bits(label,8,4),mom=bits(label,12,4),
    kanto=bits(rest,0,1)==1,weather=bits(rest,1,7),kind=bits(rest,8,4),camera=bits(rest,12,6),
    noPartner=follow==0,tallPartner=follow==2,backdrop=bits(rest,20,5),bicycle=bits(rest,25,1)==1,
    escapeRope=bits(rest,27,1)==1,fly=bits(rest,28,1)==1,callOut=bits(rest,29,1)==1,
    callIn=bits(rest,30,1)==1,radio=bits(rest,31,1)==1}
  for column,value in pairs(want) do
    if row[column]~=value then wrong[#wrong+1]=id.." "..column end
  end
  if r.u16(at+14)~=want.music then wrong[#wrong+1]=id.." music at night" end
  maps=maps+1
end
T.eq(maps,518,"every map with land")
T.eq(table.concat(wrong,", "),"","the rows are the cartridge's own headers")

-- The arrival banner is a picture of the name, so the two must agree.
local text=require("src.core.game4.Dialogue").new(cart)
wrong={}
for id,row in pairs(Maps.all) do
  if row.icon>0 and row.icon<9 and row.name:gsub(" B?%d+F$",""):lower()~=text:message(279,row.section):lower() then
    wrong[#wrong+1]=id.." "..row.name
  end
end
T.eq(table.concat(wrong,", "),"","outdoor names are the banner's")

-- HiddenItemData in script_manager.c: item, amount, two unused, index.
local at,count=find(main,word(17,1,0,0,92,1,0,1),"hidden items"),0
wrong={}
for i=0,230 do
  local item,amount,script=r.u16(at+i*8),r.u8(at+i*8+2),8000+r.u16(at+i*8+6)
  if Hidden[script]~=item or amount~=1 then wrong[#wrong+1]=script end
end
for _ in pairs(Hidden) do count=count+1 end
T.eq(count,231,"every hidden item")
T.eq(table.concat(wrong," "),"","each holds what the cartridge says")

-- SpawnPoint in spawn_warp.c, 18 bytes each.
at,wrong=find(main,word(779,63,6+8*256,60,695,397),"spawn points"),{}
for id,s in ipairs(Spawns) do
  local row=at+(id-1)*18
  local kind,center=r.u16(row),r.u16(row+4)
  local want={0x9B0+kind%256,bits(kind,8,1),bits(kind,9,1),r.u16(row+2),center%256,floor(center/256)}
  for i=0,5 do want[#want+1]=r.u16(row+6+i*2) end
  local got={s.flag,s.blackout and 1 or 0,s.fly and 1 or 0,s.center.map,s.center.x,s.center.z,
    s.land.map,s.land.x,s.land.z,s.special.map,s.special.x,s.special.z}
  if table.concat(want," ")~=table.concat(got," ") then wrong[#wrong+1]=id end
end
T.eq(#Spawns,30,"every spawn point")
T.eq(table.concat(wrong," "),"","spawn points")
T.eq(Spawns.center(185),6,"Goldenrod's Center")
T.eq(Spawns.center(88),nil,"nobody wakes up at the Lake of Rage")
T.eq(Spawns.town(88),10,"but it can be flown to")
T.eq(Spawns.town(36),nil,"and Route 32 can't")

-- ObjectEventGraphicsInfo in overlay 1: sprite, texture, then the kind of
-- billboard in the top six bits. 63 is none, which are the models and the camera.
local overlay=Overlay.read(data,1)
local o=Binary.reader(overlay)
at,count,wrong=find(overlay,word(1,0,0,2,1,0,3,2,0),"sprites"),0,{}
local asked
local spy=Actors.new({member=function(_,_,index) asked=index;error("stop",0) end})
while o.u16(at)~=0xFFFF do
  local sprite,kind=o.u16(at),floor(o.u16(at+4)/1024)
  asked=nil
  pcall(spy.frame,spy,sprite,"down",0)
  local want=kind~=63 and o.u16(at+2) or nil
  if asked~=want or kind==63 and sprite~=8192 and not Actors.models[sprite] then wrong[#wrong+1]=sprite end
  at,count=at+6,count+1
end
T.eq(count,901,"every sprite")
T.eq(table.concat(wrong," "),"","each has the cartridge's texture")

-- Everything that stands on a map has a picture or a model, from all sides.
for id,row in pairs(Maps.all) do Maps[id]=row end
local world=require("src.core.game4.World").new(cart)
local actors=Actors.new(cart)
local vars={}
for i=0x4020,0x402F do vars[tostring(i)]=1047 end
local player={sprite=97,vars=vars}
local seen={}
for id in pairs(Maps.all) do
  for _,object in ipairs(world:allObjects(id)) do seen[object.sprite]=true end
end
wrong,count={},0
for sprite in pairs(seen) do
  local drawn=Actors.sprite(player,sprite)
  if Actors.models[drawn] then
    if #actors:solid(drawn)==0 then wrong[#wrong+1]=sprite end
  elseif drawn~=8192 then
    for _,dir in ipairs({"up","down","left","right"}) do
      for frame=0,2 do
        if not actors:frame(drawn,dir,frame) then wrong[#wrong+1]=sprite end
      end
    end
  end
  count=count+1
end
T.check(count>200,"sprites in use ("..count..")")
T.eq(table.concat(wrong," "),"","none is missing")
T.eq(Actors.sprite({sprite=97},101),0,"the friend of a girl")
T.eq(Actors.sprite({sprite=0,vars={}},102),97,"the friend of a boy")
T.eq(Actors.sprite({sprite=0,vars={["16416"]=1048}},101),1048,"a script's own choice")
T.eq(Actors.sprite({sprite=0,vars={}},110),nil,"no one before a script has chosen")
T.eq(Actors.sprite(player,99),99,"an ordinary sprite")
local _,textures=actors:solid(290)
T.check(textures.textures.leag_door2 and textures.palettes.leag_door2_pl,"the League's doors have a texture")
-- Ho-Oh glides in a loop, flaps once and stays on the last picture.
T.eq(actors:frame(425,"down",0,24),actors:frame(425,"down",0,0),"gliding goes round")
T.check(actors:frame(425,"down",0,12)~=actors:frame(425,"down",0,0),"its wings move")
T.eq(actors:frame(425,"down",1,500),actors:frame(425,"down",1,54),"a flap ends")
T.check(actors:frame(263,"down",1,4).rgba~=actors:frame(263,"down",0).rgba,"an Apricorn tree shakes")
T.eq(actors:frame(350,"right",0),actors:frame(350,"up",0),"a trophy never turns")

-- FieldSystem_InitPokegearArgs: the square on the outdoor map, else the
-- header's, else where the player went in.
wrong={}
for id,row in pairs(Maps.all) do
  local p={map=id,x=40,z=70,ropeExit={map=94,x=237,z=267}}
  if row.matrix==0 then
    for z=0,16 do for x=0,46 do
      local cell=world:cell(id,x*32,z*32)
      if cell and cell.map==id then p.x,p.z=x*32+31,z*32 end
    end end
  end
  local x,z,name=Gear.location(p)
  local wantX,wantZ=row.worldX,row.worldY
  if row.matrix==0 then wantX,wantZ=floor(p.x/32),floor(p.z/32)
  elseif wantX==0 and wantZ==0 then wantX,wantZ=7,8 end
  if x~=wantX or z~=wantZ or name~=row.section then wrong[#wrong+1]=id end
end
T.eq(table.concat(wrong," "),"","the Pokégear's marker on every map")
T.same({Gear.location({map=343,x=5,z=5})},{0,0,202},"the Safari Zone without an entrance")
-- Waking up and landing both need ground to stand on.
for id,spawn in ipairs(Spawns) do
  if spawn.blackout then
    T.check(world:canStand(spawn.center.map,spawn.center.x,spawn.center.z),"floor to wake up on "..id)
  end
  if spawn.fly then T.check(world:canStand(spawn.land.map,spawn.land.x,spawn.land.z),"ground to land on "..id) end
end
T.finish()
