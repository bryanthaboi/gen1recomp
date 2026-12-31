-- Cold Storage uses the WB floor alone, including stops on the ice.
local path=os.getenv("BLACK_ROM")
if not path then print("Black ice floor skipped (set BLACK_ROM)") return end
local T=require("tests.harness")
local Ice=require("src.core.game5.field.IceGym")
local Cart=require("src.import.gen5.Cart")
local file=assert(io.open(path,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(Cart.new(function(name)
  assert(name~="a/0/7/9" and name~="a/1/5/3","unexpected Gym asset read")
  return cart.read(name)
end))
local p={map="zone:192",stage=5,flags={},vars={}}
local g={player=p,field=field}
local function slide(x,y,dir,tx,ty)
  p.x,p.y,p.dir=x,y,dir
  local a,b=Ice.preview(field,p,dir)
  T.check(a==tx and b==ty and p.x==x and p.y==y,"preview does not move player")
  local kind,nx,ny=field:step(p,dir)
  assert(kind=="floor")
  p.x,p.y=nx,ny
  local origin={x=x,y=y}
  local motion={from=origin}
  for _=1,32 do
    g.motion=nil
    if not Ice.advance(g,motion) then break end
    motion=assert(g.motion)
    assert(motion.from==origin and not motion.ice and field:tile(p,p.x,p.y)=="floor")
  end
  T.check(not g.motion and p.x==tx and p.y==ty,"stop at "..tx..","..ty)
end
slide(8,24,"up",8,15)
slide(8,15,"left",6,15)
slide(8,15,"right",12,15)
slide(8,15,"down",8,24)
slide(5,21,"right",11,21)
local item=assert(field:objectAt(p,12,21))
T.eq(item.script,7005,"uncollected item blocks slide")
p.flags[item.flag]=true
slide(5,21,"right",12,21)
T.finish("Black ice floor")
