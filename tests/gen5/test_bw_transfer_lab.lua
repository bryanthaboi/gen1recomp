-- The Poké Transfer Lab: who leaves a HeartGold adventure, what arrives, and
-- what each save holds when a write fails.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Poké Transfer Lab")
local black,gold=os.getenv("BLACK_ROM"),os.getenv("HEARTGOLD_ROM")
if not black or not gold then print("[skip] Poké Transfer Lab needs BLACK_ROM and HEARTGOLD_ROM") os.exit(0) end
local function read(path) local f=assert(io.open(path,"rb")) local s=f:read("*a") f:close() return s end
local Cart4=require("src.import.gen4.Cart")
local Serializer=require("src.core.SaveSerializer")
local SaveData=require("src.core.SaveData")
local Storage=require("src.core.game5.Storage")
local Transfer=require("src.core.game5.offline.Transfer")
local Bag4=require("src.core.game4.Inventory")
local cart=require("src.import.gen5.Cart").open(read(black),"black")
local older=Cart4.open(read(gold),"heartgold")
Cart4.cached=function() return older end
require("src.import.CacheContract").isReady=function() return true end

local hg=require("src.core.game4.Profile").new(97,"LYRA","heartgold")
hg.trainerId,hg.secretId=1234,4321
hg.party={{species=155,level=5,moves={33},hp=1,pp={}}}
hg.box={
  {species=19,pid=0xfeeeeeee,level=22,ball=495,moves={33,39},ppUps={["33"]=3},pp={},hp=1,nickname="Rémy",
    ivs={1,2,3,4,5,6},evs={10,0,0,4,0,0},item=17,pcSlot=31},
  {species=172,egg=true,pid=4,level=1,moves={84},pp={},hp=1},
  {species=158,pid=7,level=8,moves={33,57},pp={},hp=1},
  {species=16,pid=9,level=10,moves={33},pp={},hp=1,ot="REED",otId=77,otSecret=5,otGender=0,metGame=8},
  {species=92,pid=26,level=30,moves={95},pp={},hp=1,friendship=200},
}
local bytes,fail=Serializer.encode(hg),false
SaveData.listSlots=function(v) return v=="heartgold" and {{id="slot1",exists=true,name="LYRA"}} or {} end
SaveData.readSlotSource=function() return bytes end
SaveData.writeSlot=function(_,_,save) if fail then return false,"io" end bytes=Serializer.encode(save) return true end

local g={cart=cart,battle={data=require("src.core.game5.battle.Data").new(cart)},
  player=require("src.core.game5.Profile").new("black")}
local p=g.player
p.name,p.trainerId="Hilbert",3
local writes,refuse=0,false
local function write() writes=writes+1 return not refuse end
local source=Transfer.sources()[1]
T.eq(source.game,"HeartGold","the adventure's game")
local from=assert(Transfer.open(g,source))
T.eq(#from.boxes,2,"two Boxes with Pokémon")
local rows={}
for _,box in ipairs(from.boxes) do for _,row in ipairs(box.rows) do rows[row.stored.species]=row end end
T.eq(rows[172].reason,"Eggs cannot be transferred.","an Egg stays")
T.eq(rows[158].reason,"Forget the HM move first.","a hidden move stays")
T.check(rows[19].held and not rows[19].reason,"a held item is no obstacle")

local mon=assert(Transfer.convert(g,from,rows[19]))
T.eq(mon.id,19,"species")
T.eq(mon.level,22,"level")
T.eq(mon.nickname,"Rémy","nickname")
T.eq(mon.pid,0xfeeeeeee,"personality")
T.eq(mon.nature,0xfeeeeeee%25,"nature follows the personality")
T.eq(mon.otName,"LYRA","original Trainer")
T.eq(mon.otId,1234,"ID No.")
T.eq(mon.otSecret,4321,"secret ID")
T.eq(mon.otGender,1,"original Trainer's gender")
T.eq(mon.item,nil,"no item")
T.eq(mon.ball,4,"a Ball that Black lacks becomes a Poké Ball")
mon.ball=25
local BlackMon=require("src.save_convert.ds.BlackMon")
local Mon=require("src.save_convert.ds.Mon")
T.eq(BlackMon.fromRaw(g.battle.data,p,Mon.decode(Mon.encode(assert(BlackMon.toRaw(g.battle.data,p,mon))),5)).ball,25,"a Dream Ball survives an export")
T.eq(mon.metLocation,0x7531,"arrived through Poké Transfer")
T.eq(mon.origin,7,"from HeartGold")
T.eq(mon.ivs[6],6,"individual values")
T.eq(mon.evs[4],4,"effort values")
T.eq(mon.moves[1].ppUps,3,"PP Ups")
T.eq(mon.moves[1].pp,g.battle.data:pp(mon.moves[1]),"full PP")
local traded=assert(Transfer.convert(g,from,rows[16]))
T.check(traded.otName=="REED" and traded.otId==77 and traded.otSecret==5 and traded.origin==8,"a traded one keeps its Trainer")
T.eq(traded.nickname,nil,"no nickname")

local two={rows[19],rows[92]}
local whole=bytes
refuse=true
local ok,why=Transfer.commit(g,from,two,write)
T.check(not ok and why=="write" and bytes==whole and Transfer.space(p)==720 and not p.caught["19"],"nothing changes if this save fails")
refuse,fail,writes=false,true,0
ok,why=Transfer.commit(g,from,two,write)
T.check(not ok and why=="write" and Transfer.space(p)==720 and not p.caught["19"] and writes==2,"and nothing if the older one does")
fail=false
bytes=bytes.." "
ok,why=Transfer.commit(g,from,two,write)
T.check(not ok and why=="changed" and Transfer.space(p)==720,"a save that moved on is left alone")
bytes=whole
T.check(Transfer.commit(g,from,two,write),"transferred")
T.check(p.boxes[1][1].id==19 and p.boxes[1][2].id==92 and p.caught["19"],"in the Boxes and the Pokédex")
T.check(g.battle.data:valid(p.boxes[1][1]) and g.battle.data:valid(p.boxes[1][2]),"valid here")
local left=assert(Serializer.decode(bytes))
T.eq(#left.box,3,"three stay in HeartGold")
T.check(left.box[1].species==172 and left.box[2].species==158 and left.box[3].species==16,"the right ones")
T.eq(left.box[2].pcSlot,2,"in their places")
T.eq(Bag4.count(left,17),1,"the item is in the older Bag")
T.eq(#left.party,1,"the party is untouched")
T.eq(left.trainerId,1234,"the rest stays")
bytes=whole
local again=assert(Transfer.open(g,source))
local same=0
for _,box in ipairs(again.boxes) do for _,row in ipairs(box.rows) do if row.reason=="same" then same=same+1 end end end
T.eq(same,2,"nobody comes twice")
T.finish()
