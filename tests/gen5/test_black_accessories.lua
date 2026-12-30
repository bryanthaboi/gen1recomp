-- Optional BLACK_ROM for the real cartridge lookup tables. All trainers,
-- donor files and mic samples are disposable fixtures in memory.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black offline accessories")
local Save=require("src.core.SaveData")
local Serializer=require("src.core.SaveSerializer")
local Persistence=require("src.core.game5.Persistence")
local Profile=require("src.core.game5.Profile")
local Dream=require("src.core.game5.offline.Dream")
local Mic=require("src.core.game5.offline.Microphone")
local Recomp=require("src.core.game5.Recomp")
local g=require("src.core.Game5").new()
local fs=love.filesystem
local path=os.getenv("BLACK_ROM")
g.field={tile=function() return "floor" end}
g.menu,g.audio,g.time={},{effect=function() end},0
g.text={get=function(_,bank,id) return bank.."/"..id end}
if path then
  local f=assert(io.open(path,"rb"))
  g.cart=require("src.import.gen5.Cart").open(f:read("*a"))
  f:close()
  g.field=require("src.core.game5.Field").new(g.cart)
  g.text=require("src.core.game5.Text").new(g.cart)
end

local function create(name,slot,id)
  Save.setActiveSlot("black",slot)
  local p=Profile.new()
  p.name,p.cgear,p.trainerId=name,true,id
  p.badges[id]=true
  g.player=p
  assert(Persistence.write(g))
  return p
end
local peer=create("Guest","slot2",2)
local owner=create("Host","slot1",1)
local raw1,raw2=fs.read("saves/black/slot1.lua"),fs.read("saves/black/slot2.lua")
local function open()
  g.menu.recomp=Recomp.new(g)
  g.menu.recomp:action("select")
  return g.menu.recomp
end
local menu=open()
local function press(...)
  for _,key in ipairs({...}) do menu:action(key) end
  return menu:top()
end
local session=menu:top().session
T.eq(menu:top().title,"UNOVA","keyboard shortcut")
T.same(session:partners(),{"slot2"},"exclude own slot")
local _,reason=session:connect("slot1")
T.eq(reason,"Select another adventure.","select a different adventure")
T.check(not session:connect("slot1") and not session:connect("../partner"),"reject self and unregistered slots")
owner.cgear=false
press("z")
T.check(g.hint:find("C-Gear",1,true) and not session:connect("slot2"),"requires C-Gear")
owner.cgear=true
local card=press("z","z","z")
T.eq(card.title,"Guest","trainer from second slot")
T.eq(card.view[1].right,"1","saved badge count")
T.check(not session.peer.party and not session.peer.inventory,"summary contains no player table")
press("x")
T.eq(session.peer,nil,"close card releases peer")
press("x","down","z","z")
local board=menu:top()
T.eq(#board.view,12,"six pairs")
if path then
  local palettes,items=board.tables(g)
  T.check(#palettes==712 and #items==627*4,"menu tables from cartridge")
  T.check(#Dream.name(g,board.view[1])>0,"forest names from cartridge")
end
local function tap(i)
  menu:pointer((i-1)%4*64+32,math.floor((i-1)/4)*40+44)
end
tap(1)
local miss=board.view[1]==board.view[2] and 3 or 2
tap(miss)
T.check(board.missUntil and board.turns==1,"miss delay")
g.time=1
local first={}
for i,id in ipairs(board.view) do
  if first[id] then tap(first[id]) tap(i) else first[id]=i end
end
T.check(board.pairs==6 and board.turns==7,"all matches through touch")
menu:pointer(32,178)
T.eq(menu:top().title,"HABITATS","finish practice")
local garden=press("x","down","z","z")
T.check(garden.garden and garden.ids[1]<=-149,"garden board")
press("x","x","x","down","z")
local mic=press("z")
T.eq(mic.view[3].right,"268","generated microphone puff")
local function file(bytes)
  return {
    open=function(self,mode) self.mode=mode return mode=="r" end,
    close=function(self) self.closed=true end,
    getSize=function() return #bytes end,
    read=function(self,n) self.reads=(self.reads or 0)+1 return bytes:sub(1,n) end,
  }
end
local function u16(n) return string.char(n%256,math.floor(n/256)%256) end
local function u32(n) return u16(n)..u16(math.floor(n/65536)) end
local samples=(u16(24000)..u16(8000)):rep(480)
local wav="RIFF"..u32(36+#samples).."WAVEfmt "..u32(16)..u16(1)..u16(2)
  ..u32(48000)..u32(192000)..u16(4)..u16(16).."data"..u32(#samples)..samples
g:dropMicrophone(file(wav))
T.eq(mic.view[3].right,"160","48 kHz stereo resampled")
T.eq(mic.view[2].right,"49%","mono volume")
T.eq(Mic.clip(file(wav)).pcm[0],16000,"16-bit PCM mixed")
g:dropMicrophone(file(wav:sub(1,48)))
T.eq(mic.view[2].right,"0%","truncated clip cleared")
local donor=press("x","down","z")
local hg=Serializer.encode({engine="game4",version="heartgold",schema=1,trainerId=12,name="Test",sprite=97,
  party={{species=155}},box={{species=19,pid=11,level=22,moves={33},item=123},{species=172,egg=true}}})
local source=file(hg)
T.check(not g:dropDonor(source,"test.sav") and not source.reads,"ignore raw save")
T.check(g:dropDonor(source,"test.LUA") and source.mode=="r" and source.closed,"read-only donor")
T.eq(donor.view[1].right,"1","eligible boxed member")
T.eq(donor.view[3].right,"1","exclude egg")
if path then
  local fixture=require("tests.black.donor_fixture")
  g:dropDonor(file(fixture.box(251,112233,true,93)),"member.pk4")
  T.eq(donor.view[2].right,"1","decoded event export")
end
g:dropDonor(file("return os.exit(1)"),"bad.lua")
T.eq(donor.view[1].right,"--","invalid donor clears results")
g.player=peer
T.check(not g:dropDonor(source,"test.lua") and source.reads==1,"trainer switch cancels owner access")
g.player=owner
press("x","x")
T.check(session.closed and not session:connect("slot2"),"closed session cannot reopen")
T.check(not g:dropDonor(source,"test.lua"),"no file input outside activity")
T.eq(Save.activeSlot("black"),"slot1","active slot unchanged")
T.eq(fs.read("saves/black/slot1.lua"),raw1,"host save intact")
T.eq(fs.read("saves/black/slot2.lua"),raw2,"second save intact")
T.eq(owner.services.survey.passed,1,"the visit counts as a person passed by")
owner.services=nil
T.eq(Serializer.encode(owner),raw1,"no durable activity state")

-- A recruited statistician can put a thank-you on their own card. The
-- recipient picks it up only after that card has been saved and opened.
local function recruit(p)
  local survey={rank=1,request=0,passed=0,votes={},greeting="Hi!",thanks="Cheers!"}
  require("src.core.game5.Services").care(p).survey=survey
  return survey
end
local sent,received=recruit(owner),recruit(peer)
menu=open()
card=press("z","z","z")
T.eq(card.view[4].label,"Say thanks","local thank-you action")
press("down","down","down","z")
T.eq(sent.sent["2/Guest"],"Cheers!","own phrase attached to sender's card")
T.eq(fs.read("saves/black/slot2.lua"),raw2,"thank-you never changes another trainer's save")
press("x","x","x","x")
assert(Persistence.write(g))
Save.setActiveSlot("black","slot2")
g.player=peer
menu=open()
card=press("z","z","z")
T.eq(card.view[4].right,"Hi!","partner's saved greeting")
T.eq(card.view[5].right,"Cheers!","partner's saved thank-you")
press("x","z")
T.same(received.received,{["1/Host"]=true},"one acknowledgement per pair")
T.eq(fs.read("saves/black/slot2.lua"),raw2,"reading the card never autosaves")
T.finish()
