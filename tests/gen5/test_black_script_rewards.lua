local T=require("tests.harness").suite("Black script rewards")
local Script=require("src.core.game5.script.Script")
local Inventory=require("src.core.game5.Inventory")

local function words(...)
  local out={}
  for i=1,select("#",...) do
    local n=select(i,...)
    out[i]=string.char(n%256,math.floor(n/256))
  end
  return table.concat(out)
end

local function host(cart)
  local p={stage=5,gender="boy",map="route",name="A",dir="up",x=794,y=709,
    inventory={},flags={},vars={},potions=0,balls=0}
  local g={cart=cart,player=p,audio={},lines={}}
  function g.audio:effect(id) self.last=id end
  function g.audio:fanfare(id) self.cue=id end
  function g.audio:fanfarePlaying() return false end
  function g:say(text) self.lines[#self.lines+1]=text end
  return g,p
end

-- Only the tiny caller is synthetic. Deliberately invalid commands after
-- rewards exercise the real interaction-level rollback.
local function caller(g,body,obj)
  local cart=g.cart
  g.cart={member=function(_,archive,index)
    if archive=="a/0/5/7" and index==9999 then return words(2,0,0xfd13)..body end
    return cart:member(archive,index)
  end}
  local ok,err=Script.run(g,{id=1,script=9999,text=123},1,obj)
  g.cart=cart
  return ok,err
end

-- A visible pickup holds the raised item until its movement track ends.
local function event(game,...)
  local args={game,...}
  local co=coroutine.create(function() return Script.run(unpack(args)) end)
  local alive,ok,err=coroutine.resume(co)
  local waits=0
  while alive and coroutine.status(co)~="dead" and waits<100 do
    waits=waits+1
    alive,ok,err=coroutine.resume(co,true)
  end
  if not alive then return false,ok,waits end
  return ok,err,waits
end

local g,p=host()
local obj={id=5,flag=712}
local ok,err=caller(g,words(0x28,0x8001,3,0xb7,17,0x8001,0x4000,0xb5,17,0x8001,0x4001,
  0xb7,17,999,0x4002,0xb5,17,999,0x4003,0x6a,0x8011,0x4004,0xcc,0x4005,2),obj)
T.check(ok,err or "inventory operands")
T.eq(p.potions,3,"capacity checks never mutate counters")
T.eq(p.vars[0x4000],1,"capacity available")
T.eq(p.vars[0x4001],1,"grant successful")
T.eq(p.vars[0x4002],0,"capacity denied")
T.eq(p.vars[0x4003],0,"overflow rejected")
T.eq(p.vars[0x4004],712,"object flag")
T.eq(p.vars[0x4005],123,"caller bank")
ok,err=caller(g,words(0xb5,4,2,0x4006,0x23,712,0xffff))
T.check(not ok and err:find("0xFFFF",1,true),"later unsupported instruction")
T.eq(p.balls,0,"rolled back counter")
T.eq(p.vars[0x4006],nil,"rolled back destination")
T.eq(p.flags[712],nil,"rolled back flag")
ok,err=caller(g,words(0x6a,7,0x4000,2),obj)
T.check(not ok and err:find("missing pickup flag",1,true),"no guessed actor flag")

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local text=require("src.core.game5.Text").new(cart)
  local data=require("src.core.game5.battle.Data").new(cart)
  local function session(map)
    local game,player=host(cart)
    player.map=map
    game.field,game.text,game.battle=field,text,{data=data}
    return game,player,field:zone(map)
  end

  local Story=require("src.core.game5.Story")
  local route,trainer,zone=session("route")
  local npc=zone.actors[0]
  trainer.x,trainer.y=npc.x,npc.y+1
  Story.talk(route,"local",npc.x,npc.y)
  T.eq(route.scriptError,nil,"Route 1 handoff")
  T.check(trainer.potionGift and trainer.flags[132],"script flag and legacy marker")
  T.eq(trainer.potions,1,"Route 1 potion")
  T.eq(route.audio.cue,1302,"ordinary item cue")
  T.check(route.lines[2] and route.lines[2]:find("a Potion",1,true),"article from item bank")
  local n=#route.lines
  Story.talk(route,"local",npc.x,npc.y)
  T.eq(#route.lines,n+1,"repeat NPC dialogue only")
  T.eq(trainer.potions,1,"repeat cannot grant twice")
  local old,legacy=session("route")
  legacy.potionGift=true
  T.check(Script.run(old,zone,2,npc),"legacy save repeat")
  T.eq(legacy.potions,0,"already used potion stays spent")
  local full,blocked=session("route")
  blocked.potions=999
  ok,err=Script.run(full,zone,2,npc)
  T.check(ok and not blocked.flags[132] and not blocked.potionGift,err or "full gift remains available")
  T.check(Inventory.remove(blocked,17,1),"free one space")
  T.check(Script.run(full,zone,2,npc),"retry after making space")
  T.check(blocked.flags[132] and blocked.potions==999,"gift committed once")

  for _,v in ipairs({{6,17,89,187},{6,19,13,189},{328,2,355,272}}) do
    local game,player,z=session("zone:"..v[1])
    ok,err=Script.run(game,z,v[2])
    T.check(ok,err or "gift in member "..z.script)
    T.eq(Inventory.count(player,v[3]),1,"gift item from script")
    T.check(player.flags[v[4]],"gift flag from script")
    if v[3]==355 then
      T.eq(game.audio.cue,1307,"machine fanfare")
      T.check(game.lines[2] and game.lines[2]:find(text:get(54,355),1,true)
        and game.lines[2]:find(data:move(91).name,1,true),"machine and move")
    end
  end

  local multi,bag=session("zone:15")
  local give=words(0x2a,0x8000,155,0x2a,0x8001,3,0x1c,0xaf5)
  ok,err=caller(multi,give..words(0xffff))
  T.check(not ok and err:find("0xFFFF",1,true),"failed after common event")
  T.eq(bag.inventory[155],nil,"common event inventory rollback")
  ok,err=caller(multi,give..words(2))
  T.check(ok,err or "quantity common event")
  T.eq(bag.inventory[155],3,"three berries")
  T.check(multi.lines[1] and multi.lines[1]:find("3 "..text:get(280,155),1,true),"plural quantity")
  T.check(multi.lines[2] and multi.lines[2]:find(text:get(55,3),1,true),"berry pocket")
  local key,recipient=session("route")
  local receive=coroutine.create(function()
    return caller(key,words(0x2a,0x8000,442,0x2a,0x8001,1,0x1c,0xaf5,2))
  end)
  T.check(coroutine.resume(receive),"key item starts")
  T.check(key.mode=="receive" and key.receiving==442 and field.hideActors,"map presentation")
  local resumed
  resumed,ok,err=coroutine.resume(receive)
  T.check(resumed and ok and coroutine.status(receive)=="dead",err or "map presentation completes")
  T.check(recipient.townMap and not field.hideActors and not key.receiving,"model and field reset")
  T.eq(key.audio.cue,1303,"key item cue")

  local road,walker,z=session("zone:319")
  local ball=z.actors[7]
  walker.balls=999
  ok,err=event(road,z,ball.script,ball)
  T.check(ok and not walker.flags[ball.flag],err or "full bag leaves pickup")
  T.eq(walker.balls,999,"full counter unchanged")
  walker.balls=0
  local waits
  for try=1,2 do
    ok,err,waits=event(road,z,ball.script,ball)
    T.check(ok,err or "visible pickup")
    T.eq(waits>0,try==1,"pickup waits for the raised item")
  end
  T.eq(walker.balls,1,"visible pickup once")
  T.check(walker.flags[ball.flag],"visible actor hidden by its own flag")
  local tm,owner,area=session("zone:337")
  local machine=area.actors[9]
  ok,err=event(tm,area,machine.script,machine)
  T.check(ok,err or "visible machine")
  T.eq(owner.inventory[408],1,"machine item")
  T.check(tm.lines[1] and tm.lines[1]:find(data:move(Inventory.info(cart,408).machine).name,1,true),
    "found move name")
  local duplicate,holder=session("zone:337")
  assert(Inventory.add(holder,408))
  ok,err=event(duplicate,area,machine.script,machine)
  T.check(ok and holder.inventory[408]==1 and not holder.flags[machine.flag],err or "unique item capacity")
  local sign=zone.signs[5]
  for _=1,2 do
    ok,err=Script.run(route,zone,sign.script,sign)
    T.check(ok,err or "hidden pickup")
  end
  T.eq(trainer.inventory[87],1,"hidden item once")
  T.check(trainer.flags[1023],"hidden flag from member 865")
  ok,err=Script.run(route,zone,7306,ball)
  T.check(not ok and err:find("unsupported common event",1,true),"shared code is not an item")
  ok,err=caller(route,words(0xba,355,0x4001,0xba,17,0x4002,0xbb,355,0x4003,2))
  T.check(ok,err or "machine and pocket commands")
  T.eq(trainer.vars[0x4001],1,"machine")
  T.eq(trainer.vars[0x4002],0,"medicine")
  T.eq(trainer.vars[0x4003],2,"machine pocket")

  local hidden=cart:member("a/0/5/7",865)
  for _,damaged in ipairs({
    words(0x2c4+30-4,0)..hidden:sub(5),
    hidden:sub(1,0x2c4+6)..words(0x8000)..hidden:sub(0x2c4+9)
  }) do
    local broken,player=session("zone:6")
    broken.cart={member=function() return damaged end}
    ok,err=Script.run(broken,field:zone("zone:6"),8000)
    T.check(not ok and err:find("pickup",1,true),"invalid hidden record rejected")
    T.check(not next(player.inventory) and not next(player.flags),"no item or flag from invalid record")
  end
end
T.finish()
