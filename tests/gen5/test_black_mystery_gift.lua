-- Wonder Cards from the server, the album and the deliveryman in Black.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
local Base64=require("src.core.Base64")
local function le(n,size)
  local out={}
  for i=1,size do out[i]=string.char(n%256) n=math.floor(n/256) end
  return table.concat(out)
end
local function utf16(s,limit)
  local out={}
  for i=1,limit do out[i]=le(i<=#s and s:byte(i) or 0xffff,2) end
  return table.concat(out)
end
local function encode(c)
  local bytes={}
  for i=0,203 do bytes[i]="\0" end
  local function put(at,s) for i=1,#s do bytes[at+i-1]=s:sub(i,i) end end
  put(0,le(c.item or c.otId or 0,4))
  put(4,le(c.origin or 0,4))
  put(8,le(c.pid or 0,4))
  put(0x0c,le(c.ribbons or 0,2))
  put(0x0e,le(c.ball or 4,2)..le(c.held or 0,2))
  for i,id in ipairs(c.moves or {}) do put(0x10+2*i,le(id,2)) end
  put(0x1a,le(c.species or 0,2))
  put(0x1e,utf16(c.nickname or "",11))
  put(0x34,string.char(c.nature or 255,c.gender or 2,c.ability or 3,c.shine or 0))
  put(0x38,le(0,2)..le(c.met or 0,2)..string.char(c.metLevel or 0))
  for i=1,6 do put(0x42+i,string.char(c.ivs and c.ivs[i] or 255)) end
  put(0x4a,utf16(c.ot or "",8))
  put(0x5a,string.char(c.otGender or 3,c.level or 0,c.egg and 1 or 0))
  put(0x60,utf16(c.title or "A gift",37))
  put(0xb0,le(c.id,2)..string.char(c.place or 68,c.kind or 1,1))
  local out={}
  for i=0,203 do out[#out+1]=bytes[i] end
  return Base64.encode(table.concat(out))
end

local T=path and require("tests.modkit") or require("tests.harness")
local MysteryGift=require("src.core.game5.MysteryGift")
local celebi={id=1901,title="Celebi",species=251,level=10,met=30010,ot="GAME",otId=65536*3+1031,ball=16,moves={73,93}}
local card=MysteryGift.card(encode(celebi))
T.eq(card.title,"Celebi","card title")
T.eq(card.otName,"GAME","card Trainer")
T.eq(card.nickname,nil,"no nickname")
for name,bad in pairs({
  ["card number"]={id=0,species=251},["species"]={id=1,species=650},["move"]={id=1,species=251,moves={560}},
  ["level"]={id=1,species=251,level=101},["item"]={id=1,kind=2,item=0},["Pass Power"]={id=1,kind=3,item=1},
  ["IV"]={id=1,species=251,ivs={40}},
}) do T.eq(MysteryGift.card(encode(bad)),nil,"refused "..name) end
T.eq(MysteryGift.card("AAAA"),nil,"refused length")
T.eq(MysteryGift.card({}),nil,"refused type")
T.check(not MysteryGift.valid({received={[0]=true},cards={}}),"refused saved number")
T.check(not MysteryGift.valid({received={},cards={{card="AAAA",on={11,1,1}}}}),"refused saved card")
T.eq(MysteryGift.card(encode({id=5,species=251,ot="GAME",otGender=1})).otGender,1,"card Trainer gender")
T.eq(MysteryGift.card(encode({id=5,species=251})).ribbons,nil,"card without ribbons")
for bit,number in pairs({[0]=28,[4]=78,[6]=71,[12]=26,[14]=73}) do
  local ribbons=MysteryGift.card(encode({id=5,species=251,ribbons=2^bit})).ribbons
  T.eq(next(ribbons),tostring(number),"card ribbon "..bit)
  T.eq(next(ribbons,tostring(number)),nil,"only ribbon "..bit)
end
if not path then print("Black Mystery Gift screens skipped (set BLACK_ROM)") T.finish() return end

love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then require("src.mods.DSHost").start(game,"black") end
local data=game.battle.data
local Persistence=require("src.core.game5.Persistence")
local Profile=require("src.core.game5.Profile")
local GiftFeed=require("src.online.GiftFeed")

local p=game.player
p.stage,p.starter,p.name,p.season,p.townMap=5,495,"Test",1,true
p.party[1]=game.battle:mon(497,50,20)
p.map,p.x,p.y,p.dir="zone:319",754,634,"up"
T.check(Profile.valid(p,game.field,game.battle),"the test save is valid")
T.check(Persistence.write(game),"the test save is written")
game:scene("title")
game.continue,game.hasFile=Persistence.read(game)
p=assert(game.continue)

local gifts,status={},"ok"
GiftFeed.fetch=function(version) T.eq(version,"black","asks for Black's gifts") return {gifts=gifts} end
GiftFeed.poll=function(job) return status,job.gifts end
GiftFeed.cancel=function() end
local function feed(...) gifts={} for i,c in ipairs({...}) do gifts[i]={key="k"..i,card=encode(c)} end end
local function step(n) for _=1,n or 1 do game:step(1/60) end end
local function key(name) game:press(name) step(2) end
local said={}
local say=game.say
function game:say(text) said[#said+1]=text return say(self,text) end
local function heard(text)
  for _,s in ipairs(said) do if s:find(text,1,true) then return true end end
  return false
end
local function settle(want)
  for _=1,2000 do
    local s=game.service
    if game.mode==want or want=="list" and game.mode=="services" and s and not s.job then return end
    if game.mode=="dialogue" then game:press("a") end
    step()
  end
  error("stuck in "..tostring(game.mode).." waiting for "..want)
end
local function pick(label)
  settle("list")
  for i,row in ipairs(game.service.rows or game.service.buttons) do
    if row==label then game.service.index=i return key("a") end
  end
  error("no row "..label)
end
local function open()
  game:scene("titlesave")
  game.cursor=1
  key("down") key("down")
  T.eq(game.cursor,3,"Up reaches MYSTERY GIFT")
  key("a")
  settle("list")
  T.eq(game.background,"mysterygift","the menu opens")
end
local function search()
  pick("RECEIVE GIFT")
  settle("list")
  T.eq(game.service.index,2,"Nintendo WFC is chosen first")
  key("a")
  settle("confirm")
  key("a")
end
local function take(label)
  search()
  pick(label)
  settle("confirm")
  key("a")
  settle("list")
end

open()
feed()
search()
settle("list")
T.check(heard("There were no gifts to be found"),"nothing is on")
status="error"
search()
settle("list")
T.check(heard("There was a problem"),"no server")
T.eq(p.mysteryGift,nil,"nothing was saved")
status="ok"

local pass={id=2046,title="Liberty Pass",kind=2,item=574}
local egg={id=29,title="Egg",species=610,level=1,egg=true}
local entei={id=1904,title="Entei",species=244,level=30,met=30012,ot="Aldora",otId=2010*65536%4294967296+5,shine=2,nature=8}
feed(celebi,pass,egg,entei,{id=5,species=700},{id=6,title="Bad form",species=1,form=9,level=5})
take("Celebi")
T.eq(#p.mysteryGift.cards,1,"the card is in the album")
T.check(heard("deliveryman"),"sent to the deliveryman")
local onDisk=Persistence.read(game)
T.eq(onDisk.mysteryGift.cards[1].card,encode(celebi),"the save file has the card")
T.check(onDisk.mysteryGift.received[1901],"the save file has the number")
search()
settle("list")
for _,row in ipairs(game.service.rows) do T.check(row~="Celebi","a gift is offered once") end
key("b")
local write=Persistence.write
Persistence.write=function() return false,"io" end
take("Liberty Pass")
T.eq(#p.mysteryGift.cards,1,"a failed save takes the card back")
Persistence.write=write
take("Liberty Pass")
take("Egg")
take("Entei")
T.eq(#p.mysteryGift.cards,4,"four cards")

pick("CHECK THE CARD ALBUM")
pick("Celebi")
pick("Trash")
settle("list")
T.check(heard("cannot be thrown away"),"a waiting gift cannot be thrown away")
pick("Celebi")
pick("Swap")
pick("Liberty Pass")
settle("list")
T.eq(MysteryGift.card(p.mysteryGift.cards[1].card).title,"Liberty Pass","swapped")
pick("Liberty Pass")
pick("Swap")
pick("Celebi")
settle("list")
key("b")
settle("list")
key("b")
settle("title")
T.eq(game.background,"title","back at the title")
T.eq(game.script,nil,"the event is over")

game.player,game.continue=Persistence.read(game),nil
p=game.player
local zone=game.field:zone("zone:20")
local actor
for _,obj in ipairs(zone.list) do if obj.script==10397 then actor=obj break end end
local map=game.field:mapName(zone.id)
local function visible()
  for _,a in ipairs(game.field:actors(p)) do if a.id==actor.id then return a end end
end
local gift=p.mysteryGift
local function enter()
  game:event(require("src.core.game5.Story").warp,{map=map,x=actor.x,y=actor.y-1,dir="down",swift=true})
  settle("field")
  T.eq(game.scriptError,nil,"the Center opens")
end
p.mysteryGift=nil
enter()
T.check(not visible(),"no deliveryman without a gift")
T.check(Persistence.write(game),"saved in the Center")
game:scene("titlesave")
game.cursor,game.continue=1,Persistence.read(game)
game.continue.mysteryGift=gift
key("a")
settle("field")
p=game.player
T.check(visible(),"Continue brings the deliveryman in")
enter()
T.check(visible(),"the deliveryman waits in the Pokémon Center")
local function deliver()
  said={}
  game:event(require("src.core.game5.Story").talk,"local",actor.x,actor.y)
  settle("field")
  T.eq(game.scriptError,nil,"the deliveryman's script")
end
deliver()
local mon=p.party[2]
T.check(mon and data:valid(mon),"a valid Celebi")
T.eq(mon.id,251,"Celebi")
T.eq(mon.level,10,"level")
T.eq(mon.fateful,true,"fateful encounter")
T.eq(mon.metLocation,30010,"where it was met")
T.eq(mon.otName,"GAME","its Trainer")
T.check(mon.otId==1031 and mon.otSecret==3,"its Trainer's number")
T.eq(mon.ball,16,"Cherish Ball")
T.eq(mon.moves[#mon.moves].id,93,"its moves")
T.check(require("src.core.game5.script.Giveaways").matches(mon,251),"the scene accepts Celebi")
T.check(p.caught["251"],"Pokédex")
T.check(heard("Celebi"),"the message names it")
deliver()
T.eq(p.inventory[574],1,"Liberty Pass in the Bag")
T.check(require("src.core.game5.script.Giveaways").ticket(p,"liberty"),"the pier lets the player on")
deliver()
T.check(p.party[3].egg and data:valid(p.party[3]),"a valid Egg")
T.check(not p.caught["610"],"an Egg stays out of the Pokédex")
for i=4,6 do p.party[i]=game.battle:mon(504,5,20) end
deliver()
T.eq(#p.party,6,"no room in the party")
T.eq(MysteryGift.waiting(p),1,"the gift waits")
p.party[6]=nil
deliver()
T.check(p.party[6].shiny and p.party[6].nature==8,"the shiny Entei with its nature")
T.check(require("src.core.game5.script.Giveaways").matches(p.party[6],244),"the scene accepts Entei")
T.eq(MysteryGift.waiting(p),0,"everything was picked up")
deliver()
T.eq(#p.party,6,"nothing twice")
T.check(heard("I haven't received any other gifts"),"nothing else")
T.check(Profile.valid(p,game.field,game.battle),"the save is still valid")
T.check(MysteryGift.trash(p,1) and #p.mysteryGift.cards==3 and p.mysteryGift.received[1901],
  "a thrown away card stays received")
T.finish()
