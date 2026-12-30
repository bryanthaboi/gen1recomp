-- ARM9 0x0201babc and 0x0201bb5c: the icon and palette of each form, sex and Egg.
local T=require("tests.harness")
love=require("tests.love_stub")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black icons skipped (set BLACK_ROM)")
  T.finish("Black icons")
  return
end
local Icons=require("src.core.game5.Icons")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
for _,c in ipairs({
  {{id=495},997,1},{{id=201,form=27},1363,0},{{id=386,form=3},1375,0},{{id=412},831,1},{{id=412,form=2},1379,0},
  {{id=421,form=1},1385,1},{{id=493,form=5},993,0},{{id=550,form=2},1405,0},{{id=585,form=3},1413,2},{{id=585,form=6},1413,2},
  {{id=649,form=4},1429,2},{{id=586,form=9},1179,1},{{id=521,gender=1},1050,0},{{id=521,gender=0},1049,0},
  {{id=592,gender=0},1191,0},{{id=592,gender=1},1192,1},{{id=495,gender=1},997,1},
  {{id=592,gender=1,egg=true},1307,1},{{id=490,egg=true},1309,2},
}) do
  local mon=c[1]
  local member,palette=Icons.find(cart,mon)
  local name=("%d form %d%s"):format(mon.id,mon.form or 0,mon.egg and " Egg" or "")
  T.eq(member,c[2],"icon of "..name)
  T.eq(palette,c[3],"palette of "..name)
end
for id=1,649 do
  local count=cart:member("a/0/1/6",id):byte(33)
  for form=0,count-1 do
    local member=Icons.find(cart,{id=id,form=form})
    T.check(#cart:member(Icons.path,member)>0,"picture of "..id.." form "..form)
  end
end
local old=setmetatable({member=function(_,archive,index)
  local bytes=cart:member(archive,index)
  return archive=="menu_tables" and bytes:sub(1,650) or bytes
end},{__index=cart})
local ok,err=pcall(Icons.find,old,{id=386,form=1})
T.check(not ok and err:find("Please re-import Black.",1,true),"an older import asks for a new one")
T.finish("Black icons")
