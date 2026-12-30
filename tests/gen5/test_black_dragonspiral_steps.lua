-- Prepared terrain only. Script progression and reloads have separate fixtures.
local source=os.getenv("BLACK_ROM")
if not source then return end
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black tower steps")
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local Maps=require("src.core.game5.field.Maps")
local Rails=require("src.core.game5.field.Rails")
local p={stage=5,season=4,vars={},flags={}}
local dirs={U="up",R="right",D="down",L="left"}

local function anchor(id,index)
  local t=assert(field:warp(p,id,index))
  p.map,p.x,p.y,p.rail,p.upper=t.map,t.x,t.y,t.rail,nil
  T.eq(field:tile(p,p.x,p.y),"floor","anchor in "..id)
end

local function walk(path)
  local jumps=0
  for d,count in path:gmatch("([URDL])(%d+)") do
    for _=1,tonumber(count) do
      local kind,x,y,rail,err,upper,hop=field:step(p,dirs[d])
      assert(kind=="floor",err or (p.map.." blocked "..d.." at "..p.x..","..p.y))
      if hop then
        local a,_,b=Rails.world(field,p,p.x,p.y,p.rail)
        local c,_,e=Rails.world(field,p,x,y,rail)
        local span=math.sqrt((a-c)^2+(b-e)^2)
        T.check(span>1.7 and span<2.1,"two-tile jump including curved segments")
        jumps=jumps+1
      end
      p.x,p.y,p.rail,p.upper=x,y,rail,upper
      assert(field:tile(p,x,y)=="floor","unsafe landing")
    end
  end
  return jumps
end

local function exit(dir,id,x,y,rail)
  local t=field:step(p,dir)
  assert(type(t)=="table","no exit from "..p.map)
  T.same({t.map,t.x,t.y,t.rail},{field:mapName(id),x,y,rail},"destination "..id)
end

-- Check the matrix lookup in isolation. No player progression is changed.
local approach=field:zone("zone:206")
T.eq(Maps.cell(approach,0,1,4,{vars={[0x4035]=789}}),414,"base approach")
T.eq(Maps.cell(approach,0,1,4,{vars={[0x4035]=790}}),418,"selector seven")
T.eq(Maps.cell(approach,0,1,4,{vars={[0x4035]=791}}),414,"base restored")

anchor(208,0)
walk("U3 L1 U6")
T.eq(field:step(p,"up"),"wall","cannot drop off north face")
walk("D1 R6")
T.check(p.upper and field:step(p,"right")=="wall","dead-end tip")
walk("L6 D5 L2 U13")
T.check(not p.upper,"under the arch")
T.eq(field:step(p,"right"),"floor","underpass continues")
walk("U3 R11 D9 R2 U6 L13")
T.check(p.upper and p.x==12 and p.y==9,"same square above the arch")
T.eq(field:step(p,"down"),"wall","no side exit")
walk("L7 D2")
T.eq(field:step(p,"right"),"wall","no drop from western landing")
walk("D2 L4")
exit("left",209,2,0,0)

anchor(209,0)
T.eq(walk("U1 L3 U18 L4 D1 L1 D4 L1"),2,"down and left jumps")
T.eq(field:step(p,"right"),"wall","reverse ledge blocked")
T.eq(walk("L8 U2 L3 U20 L4"),3,"two more left jumps and an upward jump")
exit("left",210,30,15)
anchor(209,1)
T.eq(walk("R4 D20 R3 U2 R2 U3 R6 D3 R7 D18 R2 D1"),8,"return branch")
exit("right",208,1,14)

anchor(211,0)
T.eq(walk("R22 U3 R14 U3 L10 U3 R16 D3 L14 D3 L1 R6 D3 L9"),1,"outer to inner rings")
exit("left",212,16,28)
anchor(211,1)
T.eq(walk("R37"),1,"return ring")
exit("down",210,15,2)
T.finish()
