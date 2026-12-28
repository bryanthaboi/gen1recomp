-- Fresh copy of a field save in Nuvema Town outside Bianca's house,
-- before entering the lab, after both rivals and the scene with her dad.
assert(home:match("/single%-intro%-") and not peer and os.getenv("BLACK_CONTINUE")=="1")
local intro=require("src.core.game5.native.SingleIntro")
local view={state={}}
function view:pixel(i,x,y)
  local lcd=i==1 and core.top or core.bottom
  local p=(y*256+x)*4
  return lcd[p],lcd[p+1],lcd[p+2]
end
F(355)
assert(free() and f.zone==389 and f.party==1)
obj(9)
assert(M(5100,"A",16,function() return f.overlay==194 end))
F(210)
T(0,c.BLACK_VIDEO)
local l=intro.layout({},f,view)
assert(l.base==2 and l[1].dy+l[1].dh<17)
for i=1,10 do tap(16*i+15,52) end
T(0,c.BLACK_VIDEO)
tap(199,171)
F(340)
T(0,c.BLACK_DETAILS)
assert(f.zone==396 and core:inspect():find("nickname ABCDEFGHIJ",1,true))
assert(intro.layout({},f,view)==nil)
print("In-game nickname keyboard and ten-letter entry passed")
