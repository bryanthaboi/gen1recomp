-- BLACK_ROM=/path/to/your.nds luajit tests/gen5/test_black_gts.lua
-- The GTS of the Global Terminal in Black: what may go, how it comes back, its
-- text, and the counter's other choices.
love=require("tests.gen4.support.screens").love()
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path or path=="" then print("Set BLACK_ROM to check the GTS") T.finish("Black GTS") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local App=require("src.core.game5.gts.App")
local Battle=require("src.core.game5.Battle")
local Cargo=require("src.online.global.Cargo")
local Commands=require("src.core.game5.script.Commands")
local Field=require("src.core.game5.Field")
local Link=require("src.core.game5.global.Link")
local Profile=require("src.core.game5.Profile")

require("src.core.Input"):init()
local p=Profile.new()
p.name,p.stage,p.starter,p.postgame="Hilbert",65,495,true
p.map,p.x,p.y,p.dir="zone:41",10,5,"up"
local game={player=p,cart=cart,field=Field.new(cart),battle=Battle.new(cart),text=require("src.core.game5.Text").new(cart),time=0}
game.audio={effect=function() end,cry=function() end,fanfarePlaying=function() return false end}
function game:music(track) self.track=track end
function game:say(text) self.line=text end
function game:resume()
  local ok,err=coroutine.resume(self.script)
  assert(ok,err)
end
for id=1,649 do p.seen[tostring(id)]=true end
p.party={game.battle:mon(495,20),game.battle:mon(16,20),game.battle:mon(25,9)}
p.boxes[1]={[4]=game.battle:mon(532,30)}

local cargo=Cargo.new(5,game)
for _,ref in ipairs({{where="party",index=2},{where="box",box=1,index=4}}) do
  local mon=ref.where=="party" and p.party[ref.index] or p.boxes[1][ref.index]
  T.eq(cargo:refusal(ref),nil,"it may go")
  local again=cargo:open(cargo:pack(mon))
  T.check(again and again.id==mon.id and again.level==mon.level and again.nature==mon.nature,"it opens as it was")
  T.eq(again and again.otName,"Hilbert","with its Trainer")
end
for _,more in ipairs({{},{pid=4294967295,shiny=true,metLocation=60001,metLevel=20,metOn={10,9,18}}}) do
  local mon=game.battle:mon(495,20)
  mon.pid,mon.shiny,mon.metLocation,mon.metLevel,mon.metOn=nil,nil,nil,nil,nil
  for key,value in pairs(more) do mon[key]=value end
  local again=cargo:open(cargo:pack(mon))
  T.check(again and again.pid==more.pid and again.shiny==more.shiny and again.metLocation==more.metLocation
    and again.metLevel==more.metLevel and (again.metOn and again.metOn[3])==(more.metOn and more.metOn[3]),
    "it keeps where it was met and how it looks, or that nothing is known of it")
end
T.eq(cargo:refusal({where="party",index=6}),"missing","an empty place has nothing to give")
T.eq(cargo:pack(p.party[2]).origin,21,"it carries the game it was met in")
T.eq(p.party[2].origin,nil,"and the one in the party stays as it was")
game.battle.data.cart.version="white"
T.eq(cargo:pack(p.party[2]).origin,20,"White's own number")
game.battle.data.cart.version="black"
local bad=cargo:pack(p.party[2])
bad.id=9999
T.check(not cargo:open(bad),"no such species is taken in")

local real=game.battle:mon(533,25)
real.otName,real.otId,real.otGender,real.nickname="KAZ",4,0,"ROCKY"
local server=require("tests.gen4.support.gts").new({{id="one",record=cargo:pack(real),
  mon={species=533,level=25,gender=1,form=0,nickname="ROCKY",ot="KAZ",item=0,shiny=false,pid=5},
  wanted={species=16,gender=0,min=10,max=100},trainer={name="KAZ",gender=0,version="black"}}})
Link.transport=server.transport
local writes,broken,failed=0,false,0
Link.write=function()
  if broken then failed=failed+1 return false end
  writes=writes+1
  T.check(Profile.valid(p,game.field,game.battle),"what is written can be read again")
  return true
end
game.global=nil
App.faces=function() return {normal={},small={}} end
local function open()
  game.script=coroutine.create(function() App.open(game) end)
  game:resume()
  for _=1,4 do if not game.global and coroutine.status(game.script)~="dead" then game:resume() end end
  local app=assert(game.global)
  local poll,asked=app.poll,-9
  app.poll=function(self) asked=self.tick return poll(self) end
  local function settle()
    for _=1,30000 do
      if app.closed then return end
      app:step(1/60)
      -- A previous poll can be just one tick old while a transition is
      -- already running. Wait until this tick actually asks for input.
      if app.tick==asked then return end
    end
    error("it does not stop")
  end
  local function press(...)
    for _,key in ipairs({...}) do
      app:keypressed(key)
      for _=1,2 do if not app.closed then app:step(1/60) end end
      settle()
    end
  end
  asked=-9
  settle()
  return app,press
end
local app,press=open()
T.eq(game.track,1158,"it has its music")
for _,id in ipairs({39,40,41,49,59,61,63,65,67,68,69,73,77,88,92,101,104,106,109,110,118,124,128,139,147,159,173,180,188,213,238}) do
  local text=app:text(id,{"A","B","C","D"})
  T.check(#text>0 and not text:find("[{}]"),"line "..id.." has no codes: "..text)
end
T.eq(app:text(188)..app:text(213),"AZ","the letters come from the groups")
T.eq(#app:ofLetter(16) > 0 and app:species(app:ofLetter(0)[1]),"Abomasnow","species are in the order of their names")

-- Left at the GTS, and taken back.
press("z","right","z","down","z","z","z","z","z","z","z")
T.check(app.gts:holding()~=nil and #p.party==2,"one is left at the GTS")
T.check(Profile.valid(p,game.field,game.battle),"and the adventure is still sound")
press("z","z","z")
while app.words and app.words.waits do press("z") end
T.check(app.gts:holding()==nil and #p.party==3 and p.party[3].id==16,"and comes back")

-- A save that fails keeps it here.
broken=true
press("z","right","z","down","z","z","z","z","z","z","z")
broken=false
T.check(failed>0,"it tried to save")
T.eq(#p.party,3,"a save that fails lets nothing go")

do
  local Mail=require("src.core.game5.Mail")
  local one=p.party[2]
  local letter=Mail.new(p,143)
  letter.lines[1][3],letter.word=7,12
  local item=one.item
  Mail.give(one,letter)
  T.eq(cargo:refusal({where="party",index=2}),nil,"one with a letter may go")
  local again=cargo:open(cargo:pack(one))
  T.check(again and again.mail and again.mail.author==p.name and again.mail.lines[1][3]==7 and again.mail.word==12,"and the letter with it")
  local raw=cargo:pack(one)
  raw.mail.author="A\nB"
  T.check(not cargo:open(raw),"but not every writer")
  raw=cargo:pack(one)
  raw.mail,raw.pokerus=nil,0x43
  T.check(cargo:open(raw) and cargo:open(raw).pokerus==0x43,"the strain of Pokérus stays")
  raw.pokerus=true
  T.check(cargo:open(raw),"as does the older kind")
  one.item,one.mail=item,nil
end

-- The other counters of member 870 end without stopping the script.
local function run(op,words)
  local at,out=0,{}
  local s={g=game,member=870,limit={left=1},word=function() at=at+1 return words[at] end}
  function s:value() return self:word() end
  function s:write(id,value) out[id]=value end
  game.line=nil
  Commands[op](s)
  T.eq(at,#words,("0x%X takes its operands"):format(op))
  return out
end
T.eq(run(0x13b,{0x8010})[0x8010],1,"the counter finds a connection")
for op,words in pairs({[0x165]={2},[0x1ba]={19,0x8020}}) do
  run(op,words)
  T.check(game.line and game.line:find("getting things ready",1,true) and not game.line:find("{",1,true),
    ("0x%X says it isn't ready"):format(op))
end
T.finish("Black GTS")
