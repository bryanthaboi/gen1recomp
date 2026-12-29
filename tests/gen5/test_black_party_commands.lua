local T=require("tests.harness").suite("Black party commands")
local Script=require("src.core.game5.script.Script")
local Services=require("src.core.game5.menu.Services")
local Inventory=require("src.core.game5.Inventory")

local function words(...)
  local out={}
  for i=1,select("#",...) do
    local n=select(i,...)
    out[i]=string.char(n%256,math.floor(n/256)%256)
  end
  return table.concat(out)
end
local byte=string.char

local species={
  [1]={name="Leaf",kind=12,secondary=12,friendship=70,
    learn={{id=10,level=1},{id=11,level=5},{id=10,level=6},{id=12,level=50}}},
  [2]={name="Flame",kind=10,secondary=2,friendship=70,learn={{id=10,level=1}}},
}
local data={cart={}}
function data:personal(id) return species[id] end
function data:move(id) return {id=id,name="Move "..id,pp=id} end
function data:pp(move) return self:move(move.id).pp end
function data:mon(id,level,_,form,pid)
  return {id=id,pid=pid,level=level,form=form,hp=20,maxHp=20,moves={{id=10,pp=10}}}
end
function data:stat() return 25 end
data.cart.member=function(_,archive,index)
  if archive=="a/0/1/6" then return ("\0"):rep(56)..byte(index==1 and 1+8+64 or 0)..("\0"):rep(3) end
  if archive=="menu_tables" then return ("\0"):rep(184)..words(99,99,99,99,99,99) end
  error("unexpected member "..archive.."/"..index)
end

local function mon(id,level,extra)
  local m=data:mon(id,level)
  for k,v in pairs(extra or {}) do m[k]=v end
  return m
end

-- Runs one event to completion. Menus take keys, the name screen names.
local function run(body,options)
  options=options or {}
  local p={stage=5,flags={},vars={},map="zone:7",x=3,y=4,dir="up",money=0,party=options.party or {},
    boxes={},inventory=options.inventory or {},seen={},caught={},balls=0,potions=0,trainerId=77,name="A"}
  local g={time=0,player=p,said={},audio={effect=function() end},naming={},
    text={get=function(_,bank,id) return "t"..bank..":"..id end},
    battle={data=data,label=function(_,m) return m.nickname or species[m.id].name end,
      move=function(_,id) return data:move(id) end},
    field={clearAnimation=function() end,
      actors=function() return {{id=2,x=8,y=9}} end,
      railData=function() return {lines={[2]={startWidth=4,endWidth=4},[6]={startWidth=0,endWidth=1}}} end},
    cart={archive=function() end,member=function() return words(2,0,0xfd13)..body end}}
  function g:fight(kind,o) self.fought={kind,o} return "win" end
  function g:say(text) self.said[#self.said+1]=text end
  function g:ask(text) self.asked=text return table.remove(options.answers,1) end
  g.audio.fanfare=function() end
  function g.naming:begin(_,id) self.id=id end
  local zone={id=7,script=14,init=15,text=22,warps={},actors={}}
  local ok,err
  local co=coroutine.create(function() ok,err=Script.run(g,zone,1) end)
  assert(coroutine.resume(co))
  local keys=options.keys or {}
  for _=1,50 do
    if coroutine.status(co)=="dead" then break end
    if g.mode=="services" then
      g.resume=function(_,v) assert(coroutine.resume(co,v)) end
      Services.press(g,assert(table.remove(keys,1),"menu without a key"))
      g.warned=g.warned or g.service and g.service.warned
    elseif g.mode=="name" then assert(coroutine.resume(co,options.typed))
    else assert(coroutine.resume(co)) end
  end
  T.eq(coroutine.status(co),"dead","event finished")
  T.check(ok,err)
  return p.vars,p,g
end
local V=0x4001

-- Bag.
do
  local v=run(words(0xb8,50,3,V,0xb8,50,4,V+1,0xb9,50,V+2,2),{inventory={[50]=3}})
  T.eq(v[V],1,"enough of an item")
  T.eq(v[V+1],0,"too few of an item")
  T.eq(v[V+2],3,"item count")
end

-- Queries about single members, including an index past the party.
do
  local egg=mon(1,5,{egg=true})
  local team={mon(1,20,{metLevel=12,nickname="Bud",evs={1,2,3,4,5,6},ivs={31,31,30,30,31,30},iv=31,otId=77}),
    egg,mon(2,30,{otId=5,moves={{id=10,pp=1},{id=12,pp=1}}})}
  local v=run(words(0x102,V,0,0x102,V+1,1,0x102,V+2,5,0x108,V+3,2,0x10a,V+4,2,1,0x10a,V+5,2,3,2),{party=team})
  T.eq(v[V],0,"not an egg")
  T.eq(v[V+1],1,"an egg")
  T.eq(v[V+2],0,"empty place")
  T.eq(v[V+3],2,"move count")
  T.eq(v[V+4],12,"move in a slot")
  T.eq(v[V+5],0,"empty move slot")
  v=run(words(0x110,V,0,0x99,0x110,V+1,0,0x9e,0x110,V+2,0,0x75,0x110,V+3,2,0x75,0x112,V+4,0,
    0x113,V+5,0,0x113,V+6,2,2),{party=team})
  T.eq(v[V],12,"met level")
  T.eq(v[V+1],20,"level")
  T.eq(v[V+2],1,"nickname")
  T.eq(v[V+3],0,"no nickname")
  T.eq(v[V+4],21,"effort total")
  T.eq(v[V+5],1,"own Pokémon")
  T.eq(v[V+6],0,"foreign Pokémon")
  v=run(words(0x114,1,V,0x115,V+1,12,2,0x115,V+2,12,0,0x116,V+3,12,0x116,V+4,13,0x118,2,V+5,V+6,
    0x118,9,V+7,V+8,0x11b,V+9,V+10,2,2),{party=team})
  T.eq(v[V],1,"eggs are not counted")
  T.eq(v[V+1],1,"knows a move")
  T.eq(v[V+2],0,"does not know a move")
  T.eq(v[V+3],2,"first member with a move")
  T.eq(v[V+4],6,"nobody has the move")
  T.eq(v[V+5],1,"species found")
  T.eq(v[V+6],2,"species place")
  T.eq(v[V+7],0,"species missing")
  T.eq(v[V+9],10,"first type")
  T.eq(v[V+10],2,"second type")
  v=run(words(0x237,0,0,V,0x237,0,1,V+1,0x237,0,2,V+2,0x237,0,4,V+3,0x237,0,5,V+4,2),{party=team})
  T.eq(v[V],183,"individual value total")
  T.eq(v[V+1],31,"best individual value")
  T.eq(v[V+2],31,"HP value")
  T.eq(v[V+3],30,"Defense value")
  T.eq(v[V+4],30,"Speed value")
  local learns=Inventory.learns
  Inventory.learns=function(_,id) return id==1 end
  v=run(words(0x236,V,0,0x236,V+1,2,2),{party=team})
  Inventory.learns=learns
  T.eq(v[V],math.floor(19*15/63)+1,"Hidden Power type")
  T.eq(v[V+1],0xffff,"cannot learn Hidden Power")
end

-- Friendship, individual values.
do
  local v,p=run(words(0xfd,0,250,1,0xfd,1,200,2,0x111,0,0x49,31,0x111,0,0x46,9,2),
    {party={mon(1,5,{friendship=90,ivs={0,0,0,0,0,0},iv=0}),mon(2,5,{friendship=90})}})
  T.check(v,"friendship event")
  T.eq(p.party[1].friendship,255,"friendship cap")
  T.eq(p.party[2].friendship,0,"friendship floor")
  T.eq(p.party[1].ivs[4],31,"Speed value set")
  T.eq(p.party[1].iv,9,"HP value set")
  T.eq(p.party[1].maxHp,25,"HP recalculated")
end

-- Gifts.
do
  local gift=words(0x10c,V,2,0,10,2)
  local v,p=run(gift,{party={mon(1,5)}})
  T.eq(v[V],1,"gift accepted")
  T.eq(p.party[2] and p.party[2].id,2,"gift joins the party")
  T.check(p.caught["2"],"gift is registered")
  v,p=run(gift,{party={mon(1,5),mon(1,5),mon(1,5),mon(1,5),mon(1,5),mon(1,5)}})
  T.eq(v[V],0,"no room for a gift")
  T.eq(#p.party,6,"full party is unchanged")
end

-- Nicknames.
do
  local body=words(0x105,V,1,1,2)
  local v,p,g=run(body,{party={mon(1,5),mon(2,5)},typed="Ember"})
  T.eq(g.naming.id,2,"name screen shows the member")
  T.eq(p.party[2].nickname,"Ember","nickname")
  T.eq(v[V],1,"name changed")
  v,p=run(body,{party={mon(1,5),mon(2,5,{nickname="Ember"})}})
  T.eq(v[V],0,"name kept")
  T.eq(p.party[2].nickname,"Ember","old nickname kept")
end

-- Forgetting and teaching moves.
do
  local function team() return {mon(1,30,{moves={{id=10,pp=1},{id=99,pp=1},{id=12,pp=1},{id=13,pp=1}}})} end
  local v,p=run(words(0x109,V,V+1,0,0,0x10b,0,V+1,0,2),{party=team(),keys={"down","a"}})
  T.eq(v[V],1,"move chosen")
  T.eq(v[V+1],1,"move slot")
  T.eq(#p.party[1].moves,3,"move deleted")
  T.eq(p.party[1].moves[2].id,12,"later moves close the gap")
  v=run(words(0x109,V,V+1,0,0,2),{party=team(),keys={"b"}})
  T.eq(v[V],0,"cancelled move choice")
  local _,_,g
  v,p,g=run(words(0x109,V,V+1,0,20,0x10b,0,V+1,20,2),{party=team(),keys={"down","down","a","down","a","a"}})
  T.check(g.warned,"HM moves are refused")
  T.eq(v[V+1],2,"replaced slot")
  T.eq(p.party[1].moves[3].id,20,"taught move")
  T.eq(p.party[1].moves[3].pp,20,"taught move has full PP")
  _,p=run(words(0x10b,0,1,20,2),{party={mon(1,5)}})
  T.eq(p.party[1].moves[2].id,20,"free slot")
end

-- Tutors and the reminder.
do
  local team={mon(2,30),mon(1,30,{friendship=100})}
  local v=run(words(0x1e4,0,V,0x1e5,0,0,V+1,0x1e5,0,1,V+2,0x1e6,1,1,V+3,0x1e6,2,1,V+4,2),{party=team})
  T.eq(v[V],2,"friendship is too low")
  T.eq(v[V+1],1,"incompatible")
  T.eq(v[V+2],2,"member friendship")
  T.eq(v[V+3],338,"ultimate move")
  T.eq(v[V+4],520,"pledge move")
  team[2].friendship=255
  v=run(words(0x1e4,0,V,0x1e5,0,1,V+1,0x1e7,0,V+2,V+3,2),{party=team,keys={"right","a"}})
  T.eq(v[V],0,"tutor available")
  T.eq(v[V+1],0,"member can learn")
  T.eq(v[V+2],1,"member picked")
  T.eq(v[V+3],1,"picked place")
  v=run(words(0x1e4,0,V,2),{party={mon(2,5)}})
  T.eq(v[V],1,"nobody is compatible")
  local p
  v,p=run(words(0x1e8,V,0,0x1e8,V+1,1,0x1e9,V+2,1,2),{party=team,keys={"a","b","a"},answers={false,false,true}})
  T.eq(v[V],0,"nothing to remember")
  T.eq(v[V+1],1,"a forgotten move")
  T.eq(v[V+2],0,"move remembered")
  T.eq(p.party[2].moves[2] and p.party[2].moves[2].id,11,"remembered move")
  local Reminder=require("src.core.game5.menu.Reminder")
  local full=mon(1,60,{moves={{id=20},{id=21},{id=22},{id=23}}})
  local _,_,g=run(words(0x1e8,V,0,0x1e9,V+1,0,2),{party={full},keys={"down","down","down","up","a"},
    answers={true,false,false,false,true}})
  T.eq(g.player.vars[V+1],1,"gave up on the move")
  T.eq(#full.moves,4,"moves are kept")
  T.eq(g.stage,nil,"the list closes")
  local s={ids={1,2,3,4,5},top=1,at=3}
  local list={service=s,audio={effect=function() end}}
  Reminder.press(list,"down")
  T.eq(s.top*10+s.at,23,"the list scrolls below the fourth row")
  Reminder.press(list,"down")
  T.eq(s.top*10+s.at,23,"the list ends")
end

-- Actor positions, text and saved answers.
do
  local v=run(words(0x67,2,V,V+1,0x67,255,V+2,V+3,2))
  T.eq(v[V],8,"actor column")
  T.eq(v[V+1],9,"actor row")
  T.eq(v[V+2],3,"player column")
  T.eq(v[V+3],4,"player row")
  local p,_
  v,p=run(words(0x23a,77,2,0x23a,77,3,0x23b,77,V,0x23b,78,V+1,0x1db,4,0x229,1,V+2,0x220,251,0,V+3,V+4,2))
  T.eq(v[V],5,"trainer record")
  T.eq(v[V+1],0,"empty trainer record")
  T.eq(v[V+2],0,"no distribution ticket")
  T.eq(v[V+4],0,"no distribution Pokémon")
  T.eq(p.services.personality,4,"quiz answer")
  _,p=run(words(0x120,0,1,0x242,1,0,2),{party={mon(1,5,{nickname="Bud"})}})
  T.eq(p.services.trades[1].name,"Bud","traded Pokémon is remembered")
end

-- Rotom's appliances and Deoxys's meteorites.
do
  local function moves(m)
    local ids={}
    for i,move in ipairs(m.moves) do ids[i]=move.id end
    return table.concat(ids,",")
  end
  species[479]={name="Motor",kind=13,secondary=7,friendship=70,learn={}}
  species[386]={name="Meteor",kind=14,secondary=14,friendship=0,learn={}}
  local rotom=mon(479,30,{moves={{id=10,pp=1},{id=11,pp=1},{id=12,pp=1},{id=13,pp=1}}})
  local _,p=run(words(0x11c,0,2,1,2),{party={rotom}})
  T.eq(rotom.form,1,"appliance form")
  T.eq(moves(rotom),"10,11,315,13","appliance move takes the chosen place")
  T.eq(rotom.maxHp,25,"form stats")
  T.check(p.caught["479"],"form is registered")
  run(words(0x11c,0,0,2,2),{party={rotom}})
  T.eq(moves(rotom),"10,11,56,13","appliance moves replace each other")
  run(words(0x11c,0,0,0,2),{party={rotom}})
  T.eq(rotom.form,nil,"plain form")
  T.eq(moves(rotom),"10,11,13","appliance move is forgotten")
  local lone=mon(479,30,{form=3,moves={{id=59,pp=1}}})
  run(words(0x11c,0,0,0,2),{party={lone}})
  T.eq(moves(lone),"84","the last move becomes Thunder Shock")
  local other=mon(1,30)
  run(words(0x11c,0,0,1,2),{party={other}})
  T.eq(other.form,nil,"only Rotom uses appliances")
  local deoxys=mon(386,30)
  run(words(0x117,0,3,2),{party={deoxys}})
  T.eq(deoxys.form,3,"meteorite form")
  run(words(0x117,0,0,2),{party={deoxys}})
  T.eq(deoxys.form,nil,"meteorite returns the plain form")
end

-- A trader's rematch hands over the record kept at the trade.
do
  local _,_,g=run(words(0x120,0,1,0x94,203,0,0,1,2),{party={mon(1,40,{nickname="Bud",nature=3})}})
  T.eq(g.fought[2].trainerId,203,"rematch trainer")
  T.eq(g.fought[2].returned.name,"Bud","rematch Pokémon")
  T.eq(g.fought[2].returned.level,40,"rematch record level")
  _,_,g=run(words(0x94,203,0,0,1,2),{})
  T.eq(g.fought[2].returned,nil,"rematch without a trade record")
end

-- Gear Station's stairs join the platform ring at column 1 of path 2.
do
  local _,p=run(words(0x7c,2,0,1,2))
  T.eq(p.rail,2,"path")
  T.eq(p.x,0,"path distance")
  T.eq(p.y,-3,"path lane")
  _,p=run(words(0x7c,6,0,0,2))
  T.eq(p.y,0,"narrow path lane")
end

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local text=require("src.core.game5.Text").new(cart)
  local battle=require("src.core.game5.Battle").new(cart)
  local d=battle.data
  local function event(zoneId,entry,party,options)
    options=options or {}
    local p=require("src.core.game5.Profile").new()
    p.name,p.stage,p.starter,p.trainerId="Test",5,495,77
    p.map=field:mapName(zoneId)
    p.x,p.y,p.dir=1,1,"up"
    p.flags,p.vars,p.party=p.flags or {},options.vars or {},party
    local g={time=0,player=p,cart=cart,field=field,text=text,battle=battle,said={},naming={begin=function() end},
      audio=setmetatable({},{__index=function() return function() return false end end})}
    function g:say(line) self.said[#self.said+1]=line end
    function g:ask(line)
      self.said[#self.said+1]=line
      return not options.refuse
    end
    local ok,err
    local zone=field:zone(p.map)
    local co=coroutine.create(function() ok,err=Script.run(g,zone,entry,zone.actors[0]) end)
    local value
    for _=1,200 do
      assert(coroutine.resume(co,value))
      value=nil
      if coroutine.status(co)=="dead" then break end
      if g.mode=="services" then
        local chosen
        g.resume=function(_,v) value,chosen=v,true end
        repeat Services.press(g,assert(table.remove(options.keys,1),"menu without a key")) until chosen
      elseif g.mode=="name" then value=options.typed
      elseif g.mode=="walkscene" then field:clearAnimation() end
    end
    T.eq(coroutine.status(co),"dead","event finished")
    T.check(ok,err)
    return g,p,table.concat(g.said,"\n")
  end

  -- The seven traders share one record layout.
  for id,want in pairs({[0]={548,546,15},{546,548,15},{550,572,25},{550,572,25},{587,525,30},
      {446,573,60},{479,132,60}}) do
    local r=require("src.import.gen5.Binary").reader(cart:member("a/1/6/5",id))
    T.eq(r.u32(4),want[1],"traded species "..id)
    T.eq(r.u32(0x5c),want[2],"requested species "..id)
    T.eq(r.u32(0x0c),want[3],"traded level "..id)
  end
  local Trade=require("src.core.game5.Trade")
  local play,shown=Trade.run,nil
  Trade.run=function(_,mon,theirs,name,home) shown={mon.id,theirs.id,name,home} end
  local _,p,said=event(343,1,{d:mon(495,20),d:mon(525,33)},{keys={"right","a"}})
  Trade.run=play
  local got=p.party[2]
  T.same(shown,{525,587,got.otName,got.otId},"both Pokémon are shown in the trade")
  T.eq(got.id,587,"traded Pokémon")
  T.check(got.nickname and got.otName and got.otId==11195,"traded names and ID")
  T.eq(got.ivs[4],20,"traded individual values")
  T.check(d:valid(got),"traded Pokémon is valid")
  T.check(p.caught["587"],"trade is registered")
  T.check(not said:find("{",1,true),"trade text is complete")

  -- The original's trade runs at 60 frames a second from black to black.
  do
    local heard={}
    local g={cart=cart,battle={data=d,label=function(_,m) return m.nickname or "x" end},time=0,text=text,
      player={trainerId=1},audio={effect=function(_,id) heard[id]=true end,cry=function(_,id) heard[-id]=true end,
        fanfare=function(_,id) heard.fanfare=id end}}
    local co=coroutine.create(function() Trade.run(g,d:mon(525,33),got,got.otName,got.otId) end)
    local frames,lines=0,{}
    while true do
      assert(coroutine.resume(co))
      if coroutine.status(co)=="dead" then break end
      local line=g.stage.lines and g.stage.lines[1]
      if line~=lines[#lines] and line then lines[#lines+1]=line end
      frames,g.time=frames+1,g.time+1/60
    end
    T.eq(frames,32+42+6+4+191+0x293+6+420,"frames of a trade")
    T.eq(#lines,3,"messages of a trade")
    T.check(heard[-525] and heard[-587] and heard.fanfare==0x518 and heard[0x787],"sounds of a trade")
    T.eq(g.stage,nil,"trade is over")
  end

  -- Name Rater, move deleter and the Hidden Power guru.
  _,p,said=event(6,2225,{d:mon(495,20)},{keys={"a"},typed="Vine"})
  T.eq(p.party[1].nickname,"Vine","Name Rater")
  T.check(said:find("Vine",1,true),"new name is spoken")
  local leaf=d:mon(495,20)
  local count=#leaf.moves
  _,p=event(6,2260,{leaf},{keys={"a","down","a","a"}})
  T.eq(#p.party[1].moves,count-1,"move deleter")

  local base=d:trainer(203).party[1]
  local back=d:returned(base,{name="Bud",level=40,nature=3})
  T.eq(back.id,base.id,"rematch species")
  T.eq(back.level,65,"rematch level floor")
  T.eq(d:returned(base,{name="Bud",level=98}).level,100,"rematch level cap")
  T.eq(d:returned(base,{name="Bud",level=70}).level,75,"rematch level gain")

  -- Nacrene's side doors open onto alleys one tile wide.
  for anchor,want in pairs({[7]={629,594},[8]={651,594},[9]={660,582}}) do
    local at={map="zone:22",x=10,y=3,dir="right",stage=5,flags={},vars={},services={objects={}}}
    local land=field:warp(at,16,anchor)
    T.check(land and land.x==want[1] and land.y==want[2],"side door "..anchor)
    at.map,at.x,at.y=land.map,land.x,land.y
    T.check(field:onAnchor(at),"side door is a resting place "..anchor)
  end
  T.check(not field:onAnchor({map="zone:16",x=657,y=585}),"a front door is not")

  -- The Nacrene meteorite.
  local deoxys=d:mon(386,50)
  _,p=event(20,10270,{deoxys},{keys={"a","a","a"}})
  T.eq(p.party[1].form,1,"meteorite event")
  T.eq(p.party[1].maxHp,d:stat(p.party[1],1),"meteorite event stats")
  T.check(d:valid(p.party[1]),"changed form is valid")
end
T.finish()
