-- LuaJIT, memory-only saves. BLACK_ROM adds the supplied field/party tables.
love=require("tests.love_stub")
local T=require("tests.harness")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Services=require("src.core.game5.Services")
local Battle=require("src.core.game5.Battle")
local Field=require("src.core.game5.Field")
local Route=require("src.core.game5.field.Route")
local p=Profile.new()
local g={player=p,field={},battle=Battle.new(nil)}
local jan=os.time{year=2026,month=1,day=31,hour=23,min=59,sec=59}
local feb=jan+1
Services.visit(g,jan)
T.check(Services.valid(p,g.battle),"fresh visit")
T.eq(g.season,1,"January")
T.check(Services.daily(g,23,jan) and not Services.daily(g,23,jan),"once per day")
Services.visit(g,feb)
T.eq(g.season,2,"next month")
T.check(Services.daily(g,23,feb),"daily reset")
T.check(not Services.daily(g,23,jan),"rollback cannot reset a reward")
T.eq(p.clock.last,feb,"last trusted time")
p.clock.offset=1
Services.visit(g,jan)
T.eq(g.season,2,"profile clock offset")
p.services.care[1]={mon={},level=5}
T.check(not Services.valid(p,g.battle),"reject malformed care entry")
p.services.care={}
p.services.objects.town={[1]={x=-1,y=4}}
T.check(not Services.valid(p,g.battle),"reject malformed movement")
p.services.objects={}

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  g.cart,g.field,g.battle=cart,Field.new(cart),Battle.new(cart)
  g.text=require("src.core.game5.Text").new(cart)
  function g:ask(text) assert(text and #text>0) return self.answer end
  function g:music(id) self.song=id end
  function g:say(text) assert(text and #text>0) self.line=text end
  function g:place(target)
    p.map,p.x,p.y,p.dir=target.map,target.x,target.y,target.dir
    Services.visit(self,feb)
  end
  local function at(map,x,y,dir)
    g:place{map=map,x=x,y=y,dir=dir or "down"}
  end
  local shown
  require("src.core.game5.field.Cutin").play=function(_,id,mon) shown={id,mon} end
  p.name,p.stage,p.starter,p.townMap="Care",5,495,true
  local first,second=g.battle:mon(495,8),g.battle:mon(506,5)
  p.party={first,second}
  at("town",782,750)
  T.eq(#Services.destinations(g),1,"first outdoor destination")
  T.check(not Services.fly(g,389),"Fly move required")
  first.moves={{id=19,pp=1},{id=57,pp=1},{id=15,pp=1},{id=70,pp=1}}
  T.check(not Services.fly(g,397),"unvisited destination refused")
  at("zone:397",796,659)
  T.eq(#Services.destinations(g),2,"register visited Center town")
  T.check(Services.fly(g,389) and p.map=="town" and p.x==782 and p.y==750,"use zone spawn")
  at("zone:398",7,12,"up")
  T.check(not Services.fly(g,389),"indoor Fly refused")
  p.vars[0x407b],first.hp,first.status=1,1,1
  g.answer=false
  require("src.core.game5.field.Nurse").heal=function() end -- black_nurse_test
  Services.interact(g,"wall",7,11)
  T.check(first.hp==1 and p.vars[0x407b]==1,"declined heal")
  g.answer=true
  Services.interact(g,"wall",7,11)
  T.check(first.hp==first.maxHp and not first.status and p.vars[0x407b]==2,"heal accepted")
  T.eq(first.moves[1].pp,g.battle:move(19).pp,"restore PP")
  local sx,sy,k=Route.project(g,7,10)
  local aim=Route.pick(g,sx,sy-10*k)
  T.check(aim.use and aim.x==7 and aim.y==11,"tap nurse across counter")

  at("zone:323",6,9,"up")
  local species=g.battle.data:personal(second.id)
  second.exp=species.exp[6]-1
  T.check(Services.deposit(g,2),"deposit second")
  T.check(not Services.deposit(g,1),"last party member protected")
  Services.step(g,feb)
  T.eq(second.level,6,"care gains experience per step")
  T.check(g.battle:valid(second),"level stats use cartridge")
  T.check(Persistence.write(g),"in-memory save")
  g.player=assert(Persistence.read(g))
  p=g.player
  T.eq(p.services.care[1].mon.level,6,"reload deposited party")
  T.check(not Services.daily(g,23,feb),"daily flag persists")
  T.check(Services.withdraw(g,1) and #p.party==2,"withdraw Pokémon")
  T.check(not Services.withdraw(g,1),"no duplicated withdrawal")
  at("zone:152",23,27,"up")
  T.eq(g.field:tile(p,23,26),"actor","Cut barrier")
  Services.interact(g,"actor",23,26)
  T.eq(g.field:tile(p,23,26),"floor","Cut opens path")
  T.check(shown and shown[1]==3 and shown[2]==p.party[1],"the Pokémon is shown")
  at("zone:331",128,357)
  Services.interact(g,"wall",128,358)
  T.check(p.y==359 and g.field:tile(p,129,359)=="floor","Surf across bank")
  Services.interact(g,"wall",128,358)
  T.check(p.y==357 and not p.services.surf,"return ashore")
  at("zone:333",3,14)
  Services.interact(g,"actor",3,15)
  T.eq(g.field:objectAt(p,3,15).id,0,"Strength comes first")
  Services.interact(g,"actor",3,15)
  T.eq(g.field:objectAt(p,3,16).id,0,"push boulder")
  T.check(not Services.escape(g),"missing Escape Rope")
  p.inventory[78]=1
  at("zone:334",5,20)
  g.answer=true
  at("town",782,750)
  T.check(not Services.escape(g) and p.inventory[78]==1,"no way out of a town")
  T.eq(g.line,g.battle:msg(3,56,p.name),"the words for a wrong place")
  at("zone:334",5,20)
  p.services.escape={zone=331,anchor=0}
  T.check(Services.escape(g) and p.map=="zone:331" and not p.inventory[78],"use recorded entrance")
  T.check(Services.valid(p,g.battle),"all services remain serializable")
end
T.finish("Black overworld services")
