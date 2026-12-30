-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/spinda_test.lua
-- No two Spinda have the same spots: four of them, moved by the bytes of the
-- personality, on every front picture.
local T=require("tests.harness").suite("HeartGold Spinda")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Screens=require("tests.gen4.support.screens")
love=Screens.love()
local Forms=require("src.core.game4.Forms")
local Portrait=require("src.core.game4.battle.Portrait")
local Seen=require("src.core.game4.dex.Seen")

-- ------- the dots
local function dots(pixels)
  local out={}
  for i=0,6399 do out[i]=pixels:sub(4*i+1,4*i+4) end
  return out
end
-- What differs between two pictures: how many dots, and their middle.
local function moved(a,b)
  local n,left,top=0,80,80
  for i=0,6399 do if a[i]~=b[i] then n,left,top=n+1,math.min(left,i%80),math.min(top,math.floor(i/80)) end end
  return n,left,top
end
local function look(pid) return Forms.look(327,0,pid) end
T.eq(look(0),10327,"personality 0 has spots too")
T.eq(look(nil),10327,"and stands for a missing one")
T.eq(look(4294967295)%10000,327,"the species can be had back")
local one,two=Portrait.decode(cart,look(0))
T.check((Portrait.decode(cart,look(0x88)))~=(Portrait.decode(cart,look(0x89))),"another personality, another picture")
T.eq((Portrait.decode(cart,look(0),true)),(Portrait.decode(cart,look(99),true)),"its back is always the same")
T.eq((Portrait.decode(cart,25)),(Portrait.decode(cart,25)),"and others have none")
-- With all four far up on the left and far down on the right.
local first,last=dots(one),dots((Portrait.decode(cart,look(0xffffffff))))
local n=moved(first,last)
T.check(n>60 and n<=2*(52+52+51+74),"spots move ("..n.." dots)")
-- Only the lowest byte: that is the ear on the left.
local low=dots((Portrait.decode(cart,look(0xff))))
local count,left,top=moved(first,low)
T.check(count>0 and count<=104 and left>=0x19-8 and top>=0x0f-8,"the first byte moves the first spot only")
T.check(two~=select(2,Portrait.decode(cart,look(0xffffffff))),"both frames have them")
T.check((Portrait.decode(cart,look(7),false,false,0,0,true))~=(Portrait.decode(cart,look(7))),"a shiny one has other colors")
T.eq(Portrait.lift(cart,look(5),false),Portrait.lift(cart,327,false),"all are equally tall")
T.eq(Portrait.timing(cart,look(5),false),Portrait.timing(cart,327,false),"and move alike")

-- ------- the pictures that are kept
local kept=Portrait.get(cart,look(1000),false,1)
T.eq(Portrait.get(cart,look(1000),false,1),kept,"kept while it is needed")
for pid=1,40 do Portrait.get(cart,look(pid),false,1) end
T.check(Portrait.get(cart,look(1000),false,1)~=kept,"but not forever")
local fire=Portrait.get(cart,155,false,1)
for pid=1,40 do Portrait.get(cart,look(pid),false,1) end
T.eq(Portrait.get(cart,155,false,1),fire,"which costs no other its place")

-- ------- whose they are
T.eq(Portrait.of({species=327,pid=77}),look(77),"its own")
local p={}
Seen.see(p,{species=327,pid=1234,gender=0})
Seen.see(p,{species=327,pid=99,gender=1})
Seen.catch(p,{species=327,pid=98,gender=1})
T.eq(p.spinda,1234,"the Pokédex keeps the first one")
-- A copy has the spots of the one it copied, and loses them with its shape.
local transform=require("src.core.game4.battle.effects.Misc")
local Battle=require("src.core.game4.battle.Battle")
local Roster=require("src.core.game4.battle.Roster")
local record={species=132,level=30,moves={144},pid=5,friendship=70,pp={}}
Roster.store(record,Roster.mon(cart,record))
local b=Battle.new(cart,{name="E",trainerId=1,map=33,money=0,settings={2,1,0},party={record},box={},seen={},caught={},
  inventory={},flags={},badges=0,badgeSet={}},327,20)
b.foe.pid=4321
b.foe.gender=1
transform[57].status({battle=b,user=b.ally,target=b.foe})
T.eq(b.ally.species,327,"it has transformed")
T.eq(Portrait.of(b.ally),look(4321),"with the same spots")
T.finish()
