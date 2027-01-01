-- A bridge shares its coordinates with the ground below. Steps keep to the
-- surface at the walker's height.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black bridges")
local Binary=require("src.import.gen5.Binary")
local Field=require("src.core.game5.Field")
local Elevation=require("src.core.game5.field.Elevation")
local Winter=require("src.core.game5.field.Winter")
local function near(a,b,label) T.check(a and math.abs(a-b)<0.5,label) end
local function u16(n) return string.char(n%256,math.floor(n/256)%256) end
local function u32(n) n=n%2^32 return u16(n%65536)..u16(math.floor(n/65536)) end

-- Plane records by height, clear of those in Winter. The deck is one row, from x=30 to x=34, across
-- the seam between two blocks. Banks at 48 meet it on both sides.
local record={[0]=0,[48]=2,[-24]=3}
local archive={member=function(i)
  if i==0 then return u16(0)..u16(4096)..u16(0) end
  return u32(0)..u32(0)..u32(-48.0117*4096)..u32(24*4096)
end}
local function block(index)
  local grid,upper={},{}
  for y=0,31 do for x=0,31 do
    local wx=x+index*32
    local span=wx>=30 and wx<=34
    local ground=span and -24 or 48
    local wall=wx==32 and y==5
    local tile=u16(0)..u16(record[ground])..u16(0)..u16(wall and 1 or 0)
    grid[#grid+1]=tile
    upper[#upper+1]=span and y==5 and u16(0)..u16(record[48])..u16(0)..u16(0) or tile
  end end
  return {r=Binary.reader(table.concat(grid)..table.concat(upper)),index=index,grid=0,upper=8192,width=32,height=32}
end
local blocks={[0]=block(0),block(1)}
local field=setmetatable({ids={["zone:113"]=113},cart={archive=function() return archive end},
  zone=function() return {id=113,signs={},warpCount=0,warps={}} end,
  mapName=function() return "zone:113" end,actors=function() return {} end,curtains=function() end,
  block=function(_,id) return blocks[id] end,
  gridCell=function(_,_,x,y) if x>=0 and y>=0 and x<64 and y<32 then return math.floor(x/32),113 end end},Field)
local p={map="zone:113",flags={},vars={},stage=5}

local function walk(dx)
  p.x,p.y,p.upper=dx>0 and 29 or 35,5,nil
  for _=1,6 do
    local x=p.x+dx
    local kind,_,upper=field:tile(p,x,5)
    local deck=x>=30 and x<=34 or nil
    T.eq(kind,"floor","cross to "..x)
    T.eq(upper,deck,"surface at "..x)
    for _,season in ipairs({1,4}) do
      p.season=season
      near(Winter.focus(field,p,p.x+dx/2,5),48,"level between "..p.x.." and "..x)
    end
    p.x,p.upper=x,upper
    T.eq(field:tile(p,x,5),"floor","position remains valid")
    near(Winter.height(field,p,x,5,upper),48,"height at "..x)
    if deck then
      T.eq(field:tile(p,x,4),"wall","no step off the side")
      T.eq(field:tile(p,x,6),"wall","no step off the other side")
    end
  end
end
walk(1) walk(-1)

p.x,p.y,p.upper=31,4,nil
local kind,_,upper=field:tile(p,31,5)
T.eq(kind,"floor","pass beneath") T.eq(upper,nil,"stay on the ground")
p.y=5
T.eq(field:tile(p,32,5),"wall","a pier blocks the way beneath")
p.x=30
T.eq(field:tile(p,29,5),"wall","cannot climb the bank from beneath")
T.eq(field:tile({map=p.map,x=29,y=4,flags={},vars={}},30,4),"wall","no drop from the bank")
p.x,p.upper=29,true
T.eq(field:tile(p,29,5),"wall","no bridge surface on the bank")
p.x,p.y,p.upper=29,5,nil

-- Two people share a square of the map, one on the bridge and one beneath.
local someone={id=1,kind="actor",model=1,x=31,y=5,altitude=3}
field.actors=function() return {someone} end
p.x,p.y=30,5
p.upper=true
T.eq(field:tile(p,31,5),"actor","someone on the bridge is in the way")
near(Elevation.standing(field,p,someone),48,"they stand on the bridge")
p.upper=nil
T.eq(field:tile(p,31,5),"floor","the way beneath stays open")
someone.altitude=-1.5
T.eq(field:tile(p,31,5),"actor","someone beneath is in the way")
T.eq(Elevation.standing(field,p,someone),nil,"they stand on the ground")
p.upper=true
T.eq(field:tile(p,31,5),"floor","the bridge stays open")
field.actors=function() return {} end
p.x,p.y,p.upper=29,5,nil
local x,y,deck=Elevation.pick(field,p,48,function(h) return math.abs(h)<0.5 and 32 or 31,5 end)
T.eq(x,32,"tap on the bridge") T.eq(y,5,"tapped row") T.eq(deck,true,"tapped surface")
p.season=4
x,_,deck=Winter.pick(field,p,48,function(h) return math.abs(h)<0.5 and 32 or 31,5 end)
T.eq(x,32,"winter tap on the bridge")
-- Icirrus City plans winter taps through the ice, which looks a slide ahead.
local route=require("src.core.game5.field.Route").plan({field=field,player=p},{map=p.map,x=33,y=5,upper=true})
T.check(not route.short,"winter route reaches the bridge")
T.eq(#route.nodes,5,"winter route is straight")
for i=2,#route.nodes do T.eq(route.nodes[i].upper,true,"winter route stays up at "..route.nodes[i].x) end
 T.eq(deck,true,"tapped winter surface")

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local game=Field.new(cart)
  for season=1,4 do
    for _,span in ipairs({{188,200,{196,197,198}},{207,214,{195,196}}}) do
      for _,row in ipairs(span[3]) do
        for _,dx in ipairs({1,-1}) do
          local q={map="zone:113",stage=99,season=season,flags={},vars={},
            x=dx>0 and span[1] or span[2],y=row}
          for _=1,span[2]-span[1] do
            local kind,_,upper=game:tile(q,q.x+dx,row)
            q.x,q.upper=q.x+dx,upper
            T.check(kind=="floor" and math.abs(Elevation.height(game,q,q.x,row,upper)-48)<0.5,
              "Icirrus bridge at "..q.x..","..row.." in season "..season)
          end
          T.eq(q.upper,nil,"back on the ground")
        end
      end
    end
  end
end
T.finish()
