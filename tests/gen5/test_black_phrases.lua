-- Word entry and the people who ask for a word: Gear Station, the password
-- for the Relocator and the quiz.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black word entry")
local Phrases=require("src.core.game5.script.Phrases")
T.eq(Phrases.valid(nil),true,"a save without sentences")
T.eq(Phrases.valid({["1"]={1,0,0x5d2,0xffff}}),true,"a saved sentence")
T.eq(Phrases.valid({["5"]={1,0,0x5d2,0xffff}}),false,"a sixth sentence")
T.eq(Phrases.valid({["1"]={7,0,0x5d2,0xffff}}),false,"an unknown kind")
T.eq(Phrases.valid({["1"]={1,0,0x900,0xffff}}),false,"a word out of range")

local rom=os.getenv("BLACK_ROM")
if not rom then print("SKIP cartridge words: set BLACK_ROM") T.finish() return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local text=require("src.core.game5.Text").new(cart)
local Words=require("src.core.game5.menu.Words")
local C={}
Phrases.install(C)

local function word(id) return Phrases.word(text,id) end
T.eq(word(1),"BULBASAUR","first Pokémon")
T.eq(Phrases.first(text,156)+60,1802,"last word")
T.eq(word(Phrases.answer(cart,30)),"BIRTHDAY","the birthday question's answer")
T.eq(word(1472).." "..word(1659).." "..word(1636).." "..word(1719),"EVERYONE HAPPY SIMPLE CONNECTION","passwords")
local total=0
for i=0,Phrases.groups-1 do total=total+#cart:member(Phrases.archive,i) end
T.eq(total,3606,"words of every group")

local g={cart=cart,time=0,text=text,player={seen={["1"]=true,["460"]=true},flags={},services={visited={}}},
  font={width=function(_,s) return 6*#s end}}
T.eq(#Phrases.group(g,0),2,"only seen Pokémon")
T.eq(#Phrases.group(g,2),0,"no moves before the League")
g.player.flags[0x960]=true
T.eq(#Phrases.group(g,2),552,"moves after the League")
T.eq(#Phrases.group(g,11),0,"no pictures outside a chat")

local function run(op,values)
  local s={g=g,at=0,out={}}
  function s:value() self.at=self.at+1 return values[self.at] end
  s.word=s.value
  function s:write(id,n) self.out[id]=n end
  C[op](s)
  return s.out
end
T.eq(run(0x20c,{1,1472,1659,"r"}).r,1,"first password")
T.eq(run(0x20c,{2,1472,1659,"r"}).r,0,"first password at the second question")
T.eq(run(0x20c,{2,1636,1719,"r"}).r,1,"second password")
T.eq(run(0x20c,{1,1743,1659,"r"}).r,0,"a wrong password")
T.eq(Phrases.same(cart,1459,1440),true,"words that count as the same")
T.eq(Phrases.same(cart,1459,1474),false,"words of two sets")
local quiz=run(0x20d,{1,"q","h","a"})
T.eq(quiz.h-quiz.q,31,"hint of a question")
T.eq(quiz.a,Phrases.answer(cart,quiz.q-22),"answer of a question")

-- Type a word into the password question, letter by letter.
local entry=Words.new(g,2,{0xffff,0xffff})
g.time=1
local function choose(match)
  entry:focus(match)
  return entry:press("a")
end
local function spell(first,index)
  T.eq(entry.stage,"letter","letters are open")
  for ch in first:gmatch(".") do
    local at=("ABCDEFGHIJKLMNOPQRSTUVWXYZ!"):find(ch,1,true)-1
    choose(function(t) return t.act=="letter" and t.index==at end)
  end
  entry:press("start")
  T.eq(entry.stage,"list","words are listed")
  choose(function(t) return t.act=="word" and entry.list[t.index]==index end)
end
entry:press("a") entry:press("select")
spell("EVERY",1472)
T.eq(entry.stage..entry.cursor,"edit2","next open word")
T.eq(choose(function(t) return t.act=="confirm" end),nil,"both words are needed")
choose(function(t) return t.act=="slot" and t.slot==2 end)
entry:press("select")
spell("HAPPY",1659)
local done,result=entry:press("a")
T.eq(done and result[1]+result[2],1472+1659,"both words")

entry=Words.new(g,"sentence",Phrases.saved(g.player,1))
T.eq(entry.kind..","..entry.id..","..entry[1],"1,0,1490","first sentence of a new game")
g.time=2
entry:press("down")
for _=1,20 do entry:press("right") end
T.eq(entry.kind..","..entry.id,"2,0","the next kind of sentence")
entry:press("left") entry:press("left")
T.eq(entry.kind..","..entry.id,"1,18","back to the last kind")
entry:press("b")
for i=0,6 do
  for id=0,Phrases.sentences(text,i)-1 do assert(Phrases.slots(text,i,id)<=2) end
end
for i=0,Phrases.letters-1 do
  for _,id in ipairs(Phrases.letter(g,i)) do assert(word(id)~="") end
end
Phrases.save(g.player,2,{kind=2,id=5,9,0xffff})
T.eq(Phrases.saved(g.player,2)[1],9,"a saved sentence is kept")
T.eq(Phrases.valid(g.player.services.phrases),true,"saved sentences are valid")
T.finish()
