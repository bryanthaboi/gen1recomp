-- Aprijuice: blending by steps and days, what a glass does, the Apricorn Box
-- and the glass by key, touch and drag, Kurt and the stand. Needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold Aprijuice")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
love=setmetatable(require("tests.gen4.support.screens").love(),{__index=require("tests.love_stub")})
local cart=require("tests.gen4.support.pokeathlon").cart()
require("src.core.Input"):init(true)
local Aprijuice=require("src.core.game4.Aprijuice")
local Days=require("src.core.game4.field.Days")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local Roster=require("src.core.game4.battle.Roster")
local SaveData=require("src.core.SaveData")
local Stats=require("src.core.game4.pokeathlon.Stats")
local check,eq,same=T.check,T.eq,T.same
local g_text=function(id) return require("src.core.game4.Dialogue").new(cart):message(21,id) end
local RED,YELLOW,WHITE,BLACK=0,1,5,6

local function player(blender)
  local p=Profile.new(0,"Ethan")
  p.party={{species=155,level=30,isStarter=true,pid=12345},{species=175,level=1,egg=true,eggCycles=9},{species=16,level=20,pid=99}}
  p.starter,p.box,p.apricorns=155,{},{}
  for i=0,6 do p.apricorns[tostring(i)]=9 end
  p.flags=p.flags or {}
  if blender then p.flags["2455"]=true end
  Roster.prepare(cart,p)
  return p
end
local function steps(p,count,riding)
  for _=1,count do Aprijuice.walked(p,riding);Aprijuice.step(cart,p) end
end
local function juice(mildness,...) return {mildness=mildness,flavors={...}} end

-- ------- the save
do
  local p=player()
  local state=Aprijuice.state(p)
  check(Aprijuice.valid(state) and Profile.fields.aprijuice.valid(state),"an older save starts with nothing")
  Aprijuice.put(p,RED)
  local back=SaveData.decode(SaveData.encode(p))
  same(back.aprijuice,p.aprijuice,"it is saved")
  check(Aprijuice.valid(back.aprijuice),"and good")
  eq(#Aprijuice.state(player()).queue,0,"nobody shares it")
  for name,bad in pairs({servings=4,since=-1,mildness=256,news=9}) do
    local v=SaveData.decode(SaveData.encode(p)).aprijuice
    v[name]=bad
    check(not Aprijuice.valid(v),"a bad "..name)
  end
  back.aprijuice.queue={1,2,3,4,5,6}
  check(not Aprijuice.valid(back.aprijuice),"no more than five")
  back.aprijuice.queue={7}
  check(not Aprijuice.valid(back.aprijuice),"of seven kinds")
end

-- ------- blending
do
  local p=player()
  eq(Aprijuice.stage(p),0,"empty")
  for i=1,5 do check(Aprijuice.put(p,RED),"Apricorn "..i) end
  check(not Aprijuice.put(p,RED),"five are enough")
  eq(Aprijuice.owned(p,RED),4,"the box has fewer")
  eq(Aprijuice.stage(p),1,"it begins")
  steps(p,50) eq(Aprijuice.stage(p),2,"after 50 steps")
  steps(p,30) eq(Aprijuice.stage(p),3,"after 80")
  steps(p,19) eq(Aprijuice.state(p).servings,0,"not yet")
  steps(p,1)
  local state=Aprijuice.state(p)
  eq(state.servings,3,"three servings after 100")
  eq(#state.queue,0,"the Apricorns are gone")
  eq(state.news,Aprijuice.made,"there is something to say")
  same(state.flavors,{20,0,0,0,0},"red is spicy, and nothing goes below 0")
  eq(state.mildness,1,"a point for 100 steps")
  eq(Records.get(p,0),100,"the steps are counted")
  steps(p,200,true)
  eq(state.mildness,3,"cycling makes it milder too")
  eq(Records.get(p,1),200,"and is counted by itself")
  Aprijuice.days(p,2)
  eq(state.mildness,23,"ten for a day")
  -- More goes on top. A flavor that isn't one of the two strongest costs 10.
  Aprijuice.put(p,YELLOW) Aprijuice.put(p,2)
  steps(p,100)
  same(state.flavors,{20,4,4,0,0},"a yellow and a blue one more")
  eq(state.mildness,14,"with a third flavor")
  eq(state.news,Aprijuice.changed,"a change")
end
do
  -- Black adds two to everything and stops at 63; white takes two.
  local p=player()
  local state=Aprijuice.state(p)
  p.aprijuice=state
  state.servings,state.flavors,state.mildness=1,{40,30,20,8,1},50
  Aprijuice.put(p,BLACK)
  steps(p,100)
  -- The sum is 109: the strongest gives nine. The third to fifth grew: 10 off.
  same(state.flavors,{33,32,22,10,3},"no more than 100 in all")
  eq(state.mildness,41,"and sharper")
  Aprijuice.put(p,WHITE)
  steps(p,100)
  same(state.flavors,{31,30,20,8,1},"white waters it down")
  for left=2,0,-1 do Aprijuice.serve(p);eq(state.servings,left,"servings") end
  same(state.flavors,{0,0,0,0,0},"the last glass empties it")
  eq(state.mildness,0,"wholly")
end

-- ------- tasting and drinking
do
  local rank=Aprijuice.rank(juice(0,0,0,0,0,0))
  eq(rank[1].stat,Aprijuice.none,"nothing in it")
  rank=Aprijuice.rank(juice(0,10,10,9,9,9))
  eq(rank[1].stat,Aprijuice.mixed,"all alike")
  rank=Aprijuice.rank(juice(0,5,60,0,20,0))
  eq(rank[1].stat,1,"sour first") eq(rank[2].stat,3,"then bitter") eq(rank[3].stat,0,"then spicy")
  eq(Aprijuice.richness(juice(0,63,63,0,0,0)),100,"richness stops at 100")
  -- 40 spicy, 20 sour and no mildness: 60 and 10 more, 30, and 60 off the last.
  same(Aprijuice.change(juice(0,40,20,0,0,0)),{70,30,0,0,-60},"a sharp juice")
  same(Aprijuice.change(juice(255,40,20,0,0,0)),{70,30,0,0,-6},"the mildest")
  same(Aprijuice.change(juice(200,40,20,0,0,0)),{70,30,0,0,-12},"a mild one")
  local p=player()
  p.party[1].mood=110
  Aprijuice.feed(p,1,juice(0,40,20,0,0,0))
  eq(p.party[1].mood,127,"it lifts the mood")
  same(Aprijuice.effect(p,1),{70,30,0,0,-60},"what is left of it")
  eq(Aprijuice.effect(p,3),nil,"only for who drank")
  local plain,better=Stats.today(cart,p.party[1],nil,5),Stats.today(cart,p.party[1],Aprijuice.effect(p,1),5)
  check(better[1].stars>=plain[1].stars and better[5].stars<=plain[5].stars,"Performance follows")
  for id=55,131 do check(g_text(id),"message "..id) end
end

-- ------- the screens
local g
local function start(p,dual)
  g={cart=cart,player=p,sounds={},audio={},dualScreen=dual,dialogue=require("src.core.game4.Dialogue").new(cart),
    screen=function() end}
  g.audio.effect=function(_,id) g.sounds[id]=(g.sounds[id] or 0)+1 end
  function g.audio.stopEffect() end
end
local mouse
love.mouse={isDown=function() return mouse~=nil end,getPosition=function() return mouse[1],mouse[2] end}
local Preferences=require("src.core.game4.Preferences")
Preferences.touch=function(x,y) return 2*x,2*y end
local function run(count) for _=1,count or 1 do if g.pc then g.pc:update(1/30);if _%7==0 and g.pc then g.pc:draw() end end end end
local function key(k,count) g.pc:action(k); run(count or 20) end
local function touch(x,y,count) g.pc:pointer(x,y); run(count or 20) end
local function read() run(200);for _=1,8 do if g.pc.message then key("z",200) end end end
local function title() return g.pc.title end
local function text(id,slots) return g.dialogue:message(21,id,slots,true) end

for _,dual in ipairs({true,false}) do
  local name=dual and "two screens: " or "one screen: "
  local p=player(true)
  start(p,dual)
  local closed
  Aprijuice.open(g,function() closed=true end)
  run(20)
  eq(title(),text(28),name.."nothing in it")
  check(g.pc.message,name.."how it works")
  read()
  check(not g.pc.message,name.."once")
  key("z",40)
  check(g.pc.carried==RED,name.."a red one goes up")
  key("z",80)
  same(Aprijuice.state(p).queue,{RED},name.."and in")
  eq(title(),text(33,{"4"}),name.."four more fit")
  check(g.pc.about and g.pc.about~="",name.."the Apriblender is told about")
  key("left") key("left") key("z",40) key("x",60)
  eq(#Aprijuice.state(p).queue,1,name.."B puts it back")
  -- Held and pulled into the glass.
  mouse={35,60}
  g.pc:pointer(35,60) run(10)
  mouse={190,110} run(4)
  mouse=nil run(60)
  same(Aprijuice.state(p).queue,{RED,RED},name.."dragged in")
  mouse={83,70} g.pc:pointer(83,70) run(10)
  mouse=nil run(60)
  eq(#Aprijuice.state(p).queue,2,name.."let go elsewhere it goes home")
  touch(190,120,60)
  check(g.pc.message,name.."the juice isn't ready")
  key("z") check(not g.pc.message,name.."that is all")
  if not dual then
    key("select") check(g.pc.above,"Select turns up") key("select") check(not g.pc.above,"and down")
  end
  key("x",60)
  check(closed and not g.pc,name.."closed")
  steps(p,100)
  Aprijuice.open(g) run(20)
  check(g.pc.message,name.."news")
  read()
  check(not g.pc.message,name.."read")
  eq(Aprijuice.state(p).news,Aprijuice.quiet,name.."once")
  touch(190,120,60)
  key("down") key("z",60)
  check(g.pc.message,name.."it is tasted")
  key("z")
  touch(190,120,60)
  key("z",60)
  check(g.pc.party,name.."who drinks it?")
  key("z",60)
  eq(g.pc.slot,1,name.."the first")
  key("down",10) eq(g.pc.slot,3,name.."Eggs drink nothing")
  key("up",10)
  key("z",60)
  eq(Aprijuice.state(p).servings,2,name.."a serving less")
  for _=1,40 do if g.pc and g.pc.drinking then key("z",60) end end
  check(p.party[1].juice,name.."it drank")
  check(g.pc and g.pc.items,name.."back at the box")
  for _,id in ipairs({2337,2338,2339,2340}) do check(g.sounds[id]==1,name.."sound "..id) end
  -- Changing one's mind leads back step by step.
  touch(190,120,60) key("z",60) key("z",60) key("x",60)
  check(g.pc.party,name.."back to the party")
  key("x",60)
  check(g.pc.items,name.."and to the box")
  eq(Aprijuice.state(p).servings,2,name.."nothing is lost")
  touch(224,176,60)
  check(not g.pc,name.."closed by touch")
end

do -- only to look at, without the Apriblender
  start(player(),true)
  Aprijuice.open(g) run(20)
  eq(title(),text(27),"the box alone")
  key("right") key("right") key("z",60)
  check(not g.pc,"closed")
end
do -- Kurt
  local p=player()
  start(p,true)
  Aprijuice.kurt(g,function(what) g.given=what end)
  run(20)
  key("down") key("z")
  check(g.pc.panel,"how many?")
  key("up") key("up") eq(g.pc.panel.value,3,"three")
  key("down") key("down") key("down") eq(g.pc.panel.value,9,"around to all")
  key("z",30)
  check(g.pc.prompt and g.pc.prompt.no,"sure? NO comes first")
  key("z",30)
  check(not p.kurt and not g.pc.panel and Aprijuice.owned(p,2)==9,"no")
  key("z",30) key("down") key("z",30) key("up") key("z",60)
  check(p.kurt and p.kurt.apricorn==2 and p.kurt.quantity==9 and Aprijuice.owned(p,2)==0,"Kurt has nine blue ones")
  check(not g.pc and g.given and g.given.quantity==9,"and the screen is gone")
end
do -- the stand
  local p=player()
  start(p,true)
  local used
  Aprijuice.pour(g,juice(0,40,20,0,0,0),function(v) used=v end)
  run(20) key("x",60)
  eq(used,false,"nobody drank it")
  Aprijuice.pour(g,juice(0,40,20,0,0,0),function(v) used=v end)
  run(20) key("z",60) touch(224,155,60)
  for _=1,40 do if g.pc then key("z",60) end end
  eq(used,true,"it was drunk")
  same(p.party[1].juice,{70,30,0,0,-60},"and works")
  eq(Aprijuice.state(p).servings,0,"the Apriblender has nothing to do with it")
end
do -- Which steps count
  local game=require("src.core.Game4").new()
  local p=player()
  game.player,game.effect,game.cart=p,function() end,cart
  local dest
  game.world={step=function() return dest end}
  local sound=require("src.core.game4.field.Sound")
  local step=sound.step
  sound.step=function() end
  local function count(travel,at,how)
    local was=Records.get(p,Aprijuice.steps)
    p.travel,p.dir,dest,game.motion=travel,"right",at,nil
    dest.x,dest.z,dest.map=1,0,p.map
    game:walk("right",nil,how)
    return Records.get(p,Aprijuice.steps)-was
  end
  eq(count(nil,{}),1,"on foot")
  eq(count(nil,{jump=true}),0,"not down a ledge")
  eq(count("surf",{}),0,"not on the water")
  eq(count(nil,{},{ticks=8}),0,"not when pushed")
  sound.step=step
end
do -- It is gone after the Day-Care
  local p=player()
  p.party={{species=155,level=20,juice={1,0,0,0,0}},{species=16,level=20,juice={1,0,0,0,0}},{species=19,level=5}}
  p.daycare={mons={}}
  Roster.prepare(cart,p)
  local record=require("src.core.game4.field.DayCare").put(cart,p,1)
  check(record and record.juice==nil,"the Day-Care")
end
T.finish()
