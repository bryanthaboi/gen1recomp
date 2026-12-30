-- Cards of other Black and White players, with a server that lives in this file.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black and White passersby")
local Json=require("src.link.Json")
local Save=require("src.core.SaveData")
local Persistence=require("src.core.game5.Persistence")
local Recomp=require("src.core.game5.Recomp")
local Link=require("src.core.game5.global.Link")
local Passes=require("src.online.global.Passes")
local Entralink=require("src.core.game5.script.Entralink")
local CardData=require("src.core.game5.CardData")
require("src.core.GameVersion").set("black")

local g=require("src.core.Game5").new()
g.field={tile=function() return "floor" end}
g.menu,g.audio,g.time={},{effect=function() end},0
g.text={get=function(_,bank,id) return bank.."/"..id end}
Save.setActiveSlot("black","slot1")
local p=require("src.core.game5.Profile").new()
p.name,p.cgear,p.trainerId="Hilbert",true,3
p.badges[1],p.badges[2]=true,true
g.player=p
assert(Persistence.write(g))
p.starter,p.playtime=495,7300
p.geonet={country=220,region=4}
Link.write=function() return true end
local services=require("src.core.game5.Services").care(p)
services.answers={["2"]=2,["8"]=1,["26"]=9,["40"]=1}
services.survey={rank=1,request=7,started=1,collected={},passed=4,votes={},greeting="HELLO",thanks="THX"}

local KEY,OTHER=("a"):rep(32),("b"):rep(32)
local sent,answer,down={},nil,false
Link.transport={begin=function(_,req)
  sent[#sent+1]={path=req.url:match("/global/(.+)$"),body=Json.decode(req.body or "{}")}
  return #sent
end,poll=function(_,at)
  if down then return {status="error",err="down"} end
  local path=sent[at].path
  local out=path=="join" and {player=("1"):rep(16),token=("2"):rep(32)} or path=="passes/thank" and {thanked=true} or answer
  return {status="ok",code=200,body=Json.encode(out)}
end,release=function() end}

local function guest(key,more)
  local raw={pair=key,name="KAZ",gender=1,version="white",fresh=true,thanks=false,
    card={badges=5,seen=200,hours=12,starter=498,answers={["2"]=1},visitors={3,7}}}
  for k,v in pairs(more or {}) do raw.card[k]=v end
  return raw
end

local card=Passes.card(p)
T.same(card.answers,{["2"]=2},"only answers the office knows, and none that the card tells")
T.same({card.badges,card.hours,card.starter},{2,2,495},"badges, hours and first partner")
local text=Json.encode(card)
T.check(not text:find("geonet") and not text:find("HELLO") and not text:find("THX") and not text:find("220"),
  "no location and no typed text")

g.menu.recomp=Recomp.new(g)
local menu=g.menu.recomp
menu:action("select")
menu:action("z")
for _=1,4 do menu:action("down") end
menu:action("z")
local page=menu:top()
T.eq(page.title,"PASSERSBY","page")
local function settle() for _=1,20 do menu:captureInput() end end
menu:action("down") menu:action("z") settle()
T.eq(#sent,0,"nothing is sent before the player turns the card on")
menu:action("up") menu:action("z")
T.eq(page.view[1].right,"On","card shared")
answer={cards={guest(KEY),guest(OTHER,{answers={["2"]=3}})},thanks={KEY}}
menu:action("down") menu:action("z") settle()
T.same({sent[1].path,sent[2].path},{"join","passes/look"},"one request after joining")
T.eq(#page.view,3,"a card with a wrong answer is left out")
T.eq(services.survey.passed,5,"one more person passed by")
T.same(services.survey.votes[2],{[KEY]=1},"the answer counts for the survey")
T.eq(services.survey.received[KEY],true,"their thanks arrived")
local rows=require("src.core.game5.menu.TrainerCard").rows
g.text.bank=function() return {u16=function() return 0 end} end
local shown
CardData.debut=function() end
p.cgear=true
for _,row in ipairs(rows(g)) do if row[1]==16 then shown=row[2] end end
T.eq(shown,5,"People passed by on the Trainer Card")
answer.cards[1].fresh=false
menu:action("z") settle()
T.eq(services.survey.passed,5,"the same card counts once")
menu:action("down") menu:action("z")
T.eq(menu:top().title,"KAZ","card opens")
T.eq(#g.field.linkPeer.visitors,2,"their visitors are in the Entralink")
for _=1,4 do menu:action("down") end
menu:action("z") settle()
T.same({sent[#sent].path,sent[#sent].body.pair},{"passes/thank",KEY},"thanks go to the server")
T.check(services.survey.sent[KEY]=="THX" and not Json.encode(sent[#sent].body):find("THX"),"but not the words")
menu:action("x")
down=true
menu:action("up") menu:action("z") settle()
T.eq(page.footer,"The server cannot be reached.","closes cleanly without a server")
T.check(require("src.core.game5.script.CityActivities").valid(services.survey),"the save accepts it")
T.check(Entralink~=nil and require("src.online.global.State").valid(p.globalTerminal),"and the player")
T.finish()
