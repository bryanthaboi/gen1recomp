-- Items that change effort, PP, friendship or form, and those for the field.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then return T.finish("Black items") end
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Inventory=require("src.core.game5.Inventory")
local Persistence=require("src.core.game5.Persistence")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.opening=nil
g:scene("field")
local p,data=g.player,g.battle.data
p.stage,p.starter,p.name,p.season=5,495,"Test",1
g.season=1
p.services={visited={},claimed={},care={},objects={}}
local function fresh(id,level)
  p.party={g.battle:mon(id or 497,level or 50,20)}
  p.party[1].friendship,p.party[1].ball=70,4
  return p.party[1]
end
local function use(id,slot)
  if Inventory.count(p,id)==0 then assert(Inventory.add(p,id,99)) end
  return Inventory.use(data,p,id,1,slot)
end

local mon=fresh()
local max=mon.maxHp
local ok,words=use(45)
T.check(ok and mon.evs[1]==10 and mon.friendship==75,"HP Up")
T.eq(words,g.battle:label(mon).."'s base HP\nrose!","in the cartridge's words")
T.check(mon.maxHp==max+1 and mon.hp==mon.maxHp,"and its HP follows")
mon.evs[2]=96
T.check(use(46) and mon.evs[2]==100,"a vitamin stops at 100")
local left=Inventory.count(p,46)
T.check(not use(46) and Inventory.count(p,46)==left,"and is kept after that")
T.check(use(566) and mon.evs[2]==101,"a wing does not stop there")
mon.evs={0,255,250,0,0,0}
T.check(not use(566),"255 is the most for one stat")
T.check(use(48) and mon.evs[4]==5,"and 510 for all")
T.check(not use(49),"none is left")
mon.friendship=70
T.check(use(169+1) and mon.evs[2]==245 and mon.friendship==80,"Kelpsy Berry")
mon.friendship=255
ok,words=use(170)
T.check(ok and words:find("adores you!\fIts base Attack",1,true),"it can't be friendlier")
mon.evs[2],mon.friendship=0,199
ok,words=use(170)
T.check(ok and mon.friendship==204 and words:find("can't go lower",1,true),"no effort left")
T.check(not use(170) or mon.friendship>204,"the berry goes by friendship alone")
mon.friendship=255
T.check(not use(170),"and then does nothing")
mon.friendship=250
mon.hp=1
T.check(use(35) and mon.friendship==235,"Energy Root is bitter")

mon=fresh(292,50)
T.check(not use(45) and use(46) and mon.maxHp==1,"HP Up does nothing for Shedinja")

mon=fresh()
local move=mon.moves[1]
local base=data:move(move.id).pp
move.pp=3
T.check(use(51,1) and move.ppUps==1 and data:pp(move)==base+math.floor(base/5) and move.pp==3+math.floor(base/5),"PP Up")
T.check(use(53,1) and move.ppUps==3 and data:pp(move)==base+math.floor(base*3/5),"PP Max")
T.check(not use(51,1) and not use(53,1),"three is the most")
require("src.core.game5.Party").heal(data,p)
T.eq(move.pp,data:pp(move),"a Center fills them all")
T.check(data:valid(mon) and Persistence.write(g,"slot1"),"saved")
T.eq(Persistence.read(g,"slot1").party[1].moves[1].ppUps,3,"and read back")
move.ppUps=4
T.check(not data:valid(mon),"four are refused")
move.ppUps=3
mon.moves[2]={id=166,pp=1}
T.check(not use(51,2),"Sketch can't have more")

p.party[2]=g.battle:mon(495,10,20)
p.party[1].hp,p.party[2].hp=0,0
T.check(use(44) and p.party[1].hp==p.party[1].maxHp and p.party[2].hp==p.party[2].maxHp,"Sacred Ash")
for id=159,163 do T.check(not Inventory.usable(cart,id),"only a held berry") end
T.finish("Black items")
