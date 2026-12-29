-- Ground heights read from a collision tile's normal and plane.
love=require("tests.love_stub")
local T=require("tests.harness")
local Binary=require("src.import.gen5.Binary")
local Elevation=require("src.core.game5.field.Elevation")
local bit=require("bit")
local function u16(n) return string.char(n%256,math.floor(n/256)%256) end
local function u32(n) n=bit.tobit(n)%2^32 return u16(n%65536)..u16(math.floor(n/65536)) end
local function near(a,b,label) T.check(math.abs(a-b)<0.01,label.." "..a) end

-- Normal 0 is level. Normal 1 climbs one unit per unit to the right.
local tables={
  normals=Binary.reader(u16(0)..u16(4096)..u16(0)..u16(65536-2896)..u16(2896)..u16(0)),
  planes=Binary.reader(u32(0)..u32(-32*4096)..u32(0)),
}
local function tile(shape,record,flags) return u16(shape)..u16(record)..u32(flags or 0) end
local pair=u16(4)..u16(0)..u16(2)..u16(1)
local r=Binary.reader(tile(0,1)..tile(4,2)..tile(2,0)..tile(1,1)..pair)
local block={r=r,grid=0,width=4,height=1}
near(Elevation.sample(tables,block,0,0),32,"level tile")
near(Elevation.sample(tables,block,1,0),-8,"slope center")
near(Elevation.sample(tables,block,1.25,0),-4,"slope partway")
near(Elevation.sample(tables,block,2-0.4,0-0.4),1.6,"first triangle")
near(Elevation.sample(tables,block,2.4,0.4),32,"second triangle")
T.eq(Elevation.sample(tables,block,3,0),0,"tile with no surface")
T.eq(Elevation.height({ids={},gridCell=function() return 1 end,block=function() return block end,
  cart={archive=function() error("absent") end}},{},0,0),0,"import without the tables")

-- A stairwell: the ray meets the rail first and the lower step behind it.
local height=Elevation.height
Elevation.height=function(_,_,x,y) return x==9 and y==2 and -8 or 0 end
local stairs={tile=function(_,_,x,y) return y==3 and "wall" or x==9 and y==2 and {} or "floor" end}
local function pick(at) return table.concat({Elevation.pick(stairs,{x=4,y=6},0,at)},",") end
T.eq(pick(function(h) return 9,h==0 and 3 or 2 end),"9,2","a tap on the stairs reaches the steps")
T.eq(pick(function() return 7,3 end),"7,3","a tap on a plain wall stays on it")
Elevation.height=height

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local function height(map,x,y,season)
    return Elevation.height(field,{map="zone:"..map,x=x,y=y,season=season or 1,vars={},flags={},stage=99},x,y)
  end
  local floors={[205]={180,143},[210]={20,12},[138]={32,65}}
  for map,at in pairs(floors) do T.check(height(map,at[1],at[2])>4,"raised ground in zone "..map) end
  -- The hangar and mountain decks were measured on their models.
  near(math.floor(height(199,40,9,4)+0.5),40,"mountain ledge")
  local Cannon=require("src.core.game5.field.CannonView")
  local p={map="zone:108",x=0,y=0,season=1,vars={},flags={},stage=99,services={objects={}}}
  local off,seen=0,0
  for y=0,63 do for x=0,31 do
    local ok,kind=pcall(field.tile,field,p,x,y)
    if ok and kind~="wall" then
      seen=seen+1
      if math.abs(Cannon.height(field,p,x,y)-Elevation.height(field,p,x,y))>2.5 then off=off+1 end
    end
  end end
  T.check(seen>100 and off==0,"hangar decks agree with their model "..off.."/"..seen)
end
T.finish("Black ground elevation")
