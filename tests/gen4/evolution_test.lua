-- Every way to evolve, what changes with it, and the scene from its first
-- message to its last.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/evolution_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold evolution")
local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Binary=require("src.import.gen5.Binary")
local Dialogue=require("src.core.game4.Dialogue")
local Evolution=require("src.core.game4.Evolution")
local Identity=require("src.core.game4.Identity")
local Inventory=require("src.core.game4.Inventory")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local text=Dialogue.new(cart)

local clock=os.date
local function at(hour)
  os.date=function(format,time) return format=="*t" and not time and {hour=hour,min=0} or clock(format,time) end
end
local function record(species,level,extra)
  local r={species=species,level=level,moves={33},pid=0,friendship=0,pp={},ot="Ethan",otId=1}
  for k,v in pairs(extra or {}) do r[k]=v end
  Identity.prepare(cart,r)
  Roster.store(r,Roster.mon(cart,r))
  return r
end
local function player(...) return {name="Ethan",trainerId=1,map=33,settings={1,1,0},party={...},box={},
  seen={},caught={},inventory={}} end
local function becomes(p,r,item) return (Evolution.target(cart,p,r,item)) end

-- ------- every row of the cartridge's table

-- What fulfils a row. The second is a record that doesn't.
local function level(species,param) return record(species,param),param>1 and record(species,param-1) end
local function sexed(gender)
  return function(species,param)
    local good
    for pid=0,255,3 do if Identity.gender(cart,species,pid)==gender then good=pid break end end
    if not good then return end
    local bad
    for pid=0,255,3 do if Identity.gender(cart,species,pid)==1-gender then bad=pid break end end
    return good,bad,param
  end
end
local function shaped(compare)
  return function(species,param)
    local good,bad
    for iv=0,31 do for nature=0,24,5 do
      local r=record(species,param,{ivs={0,iv,31-iv,0,0,0},pid=nature})
      local mon=Roster.mon(cart,r)
      if compare(mon.attack,mon.defense) then good=good or r else bad=bad or r end
    end end
    return good,bad
  end
end
local function held(species,param) return record(species,20,{item=param}),record(species,20) end
local function high(from)
  return function(species,param)
    return record(species,param,{pid=(from+20)*65536}),record(species,param,{pid=((from+5)%10+20)*65536})
  end
end
local cases={
  {make=function(s) return record(s,20,{friendship=220}),record(s,20,{friendship=219}) end},
  {hour=12,off=21,make=function(s) return record(s,20,{friendship=220}),record(s,20,{friendship=219}) end},
  {hour=21,off=12,make=function(s) return record(s,20,{friendship=220}),record(s,20,{friendship=219}) end},
  {make=level},
  [8]={make=shaped(function(a,d) return a>d end)},[9]={make=shaped(function(a,d) return a==d end)},
  [10]={make=shaped(function(a,d) return a<d end)},[11]={make=high(0)},[12]={make=high(5)},[13]={make=level},
  [15]={make=function(s,param) return record(s,20,{beauty=param}),record(s,20) end},
  [18]={hour=12,off=21,make=held},[19]={hour=21,off=12,make=held},
  [20]={make=function(s,param) return record(s,20,{moves={33,param}}),record(s,20) end},
  [21]={make=function(s) return record(s,20),record(s,20) end},
}
local seen,rows={},0
for species=1,493 do
  local data=Binary.reader(cart:member("a/0/3/4",species))
  for pos=0,math.min(data.size,42)-6,6 do
    local method,param,target=data.u16(pos),data.u16(pos+2),data.u16(pos+4)
    if method>0 and target>0 then
      rows=rows+1
      seen[method]=(seen[method] or 0)+1
      local name="species "..species.." by "..method
      local case=cases[method]
      if method==5 or method==6 then
        for _,hour in ipairs({12,21}) do
          at(hour)
          -- Nothing but the trade is asked for, and nothing else will do.
          local r=record(species,100,{item=method==6 and param or nil})
          T.check(becomes(player(r),r)~=target,name..": only a trade, and there is none")
          T.check(becomes(player(r),r,param>0 and param or 110)==nil,name..": nor by using the item")
        end
      elseif method==7 or method==16 or method==17 then
        at(12)
        local wanted=method==16 and 0 or method==17 and 1 or nil
        for gender=0,1 do
          for pid=0,255,3 do
            if Identity.gender(cart,species,pid)==gender then
              local r=record(species,20,{pid=pid,item=229})
              T.eq(becomes(player(r),r,param)==target,wanted==nil or wanted==gender,name.." for gender "..gender)
              T.check(becomes(player(r),r,95)==nil,name..": not with something else")
              break
            end
          end
        end
      elseif method==22 or method==23 then
        at(12)
        local good,bad=sexed(method-22)(species,param)
        local r=record(species,param,{pid=good})
        T.eq(becomes(player(r),r),target,name)
        if bad then r=record(species,param,{pid=bad}) T.check(becomes(player(r),r)~=target,name..": not the other") end
        r=record(species,param-1,{pid=good})
        T.check(becomes(player(r),r)~=target,name..": not before its level")
      elseif case then
        at(case.hour or 12)
        local good,bad=case.make(species,param)
        if T.check(good,name.." can happen") then
          local p=player(good)
          if method==21 then
            T.check(becomes(p,good)~=target,name..": not alone")
            p.party[2]=record(param,10)
          end
          T.eq(becomes(p,good),target,name)
          good.egg=true
          T.eq(becomes(p,good),nil,name..": not an Egg")
          good.egg=nil
          if case.off then
            at(case.off)
            T.check(becomes(p,good)~=target,name..": not at that hour")
          end
          at(case.hour or 12)
          if good.item==nil then
            good.item=229
            T.eq(becomes(p,good),species==64 and target or nil,name..": an Everstone stops it")
          end
        end
        if bad and method~=21 then T.check(becomes(player(bad),bad)~=target,name..": not without it") end
      elseif method~=14 then
        at(12)
        local r=record(species,100,{friendship=0})
        T.check(method>=24 and method<=26 and becomes(player(r),r)~=target,name..": there is no such place here")
      end
    end
  end
end
T.check(rows>200,"the table was read: "..rows)
for method=1,26 do T.check(seen[method],"method "..method.." is in the table") end
os.date=clock

do
  local r=record(172,20,{friendship=255,form=1})
  T.eq(becomes(player(r),r),nil,"the Pichu with the spiky ear never evolves")
end

-- ------- what changes
do
  local p=player(record(155,14,{nickname="Ember",friendship=80}))
  local r=p.party[1]
  local before=Roster.mon(cart,r)
  r.hp=r.maxHp-5
  local answer
  local species,method=Evolution.target(cart,p,r)
  Evolution.play(nil,cart,p,r,species,method,{},function(evolved) answer=evolved end)
  local mon=Roster.mon(cart,r)
  T.same({answer,r.species,r.nickname,r.level},{true,156,"Ember",14},"Cyndaquil evolves and keeps its name")
  T.check(mon.maxHp>before.maxHp and r.hp==mon.maxHp-5 and r.maxHp==mon.maxHp,"its HP grows along")
  T.check(p.seen["156"] and p.caught["156"],"the Pokédex has it")

  -- A Nincada with room beside it and a Poké Ball.
  for _,case in ipairs({{balls=1,size=1,left=true},{balls=0,size=1},{balls=1,size=6}}) do
    p=player()
    for i=1,case.size do p.party[i]=record(290,20,{item=i==1 and 158 or nil,nickname="Bug"}) end
    p.inventory["4"]=case.balls>0 and case.balls or nil
    r=p.party[1]
    species,method=Evolution.target(cart,p,r)
    Evolution.play(nil,cart,p,r,species,method,{},function() end)
    T.eq(r.species,291,"Ninjask")
    local shed=p.party[case.size+1]
    T.eq(shed~=nil,case.left==true,"Shedinja needs a place and a Ball: "..case.size..", "..case.balls)
    if shed then
      T.same({shed.species,shed.maxHp,shed.hp,shed.ball,shed.pid},{292,1,1,4,r.pid},"what is left of it")
      T.check(shed.item==nil and shed.nickname==nil and r.item==158,"without the item or the name")
      T.check(shed.moves~=r.moves,"with moves of its own")
      T.eq(Inventory.count(p,4),0,"in the Ball from the Bag")
      T.check(p.caught["292"],"also in the Pokédex")
    end
  end

  -- The Razor Fang is gone afterwards.
  at(21)
  r=record(207,30,{item=327})
  p=player(r)
  species,method=Evolution.target(cart,p,r)
  Evolution.play(nil,cart,p,r,species,method,{},function() end)
  T.same({r.species,r.item},{472,nil},"Gliscor used up its Razor Fang")
  os.date=clock

  -- A stone from the Bag.
  r=record(133,20,{item=229})
  p=player(r)
  p.inventory={["84"]=1,["80"]=1}
  T.check(not Inventory.use(p,80,r,cart),"a Sun Stone does nothing for Eevee")
  T.eq(Inventory.count(p,80),1,"and stays")
  T.check(Inventory.use(p,84,r,cart),"a Water Stone does")
  T.same({r.species,Inventory.count(p,84),r.item},{134,0,229},"even with an Everstone")
end

-- ------- the scene
local function show(r,p,opts,press)
  local log={cues={},texts={},music={}}
  local audio={}
  function audio:effect(id) log.cues[#log.cues+1]=id end
  function audio:fanfare(id) log.cues[#log.cues+1]="fanfare "..id end
  function audio:cry(id) log.cues[#log.cues+1]="cry "..id end
  function audio:play(id) log.music[#log.music+1]=id end
  function audio:stopMusic() log.music[#log.music+1]="stop" end
  function audio:ambient() end
  function audio:fanfarePlaying() return false end
  audio.cryPlaying=audio.fanfarePlaying
  local before={}
  local game={cart=cart,player=p,audio=audio,dialogue=text,battle=before}
  local species,method=Evolution.target(cart,p,r,opts.item)
  T.check(species,"there is something to show")
  Evolution.play(game,cart,p,r,species,method,opts,function(evolved)
    log.evolved=evolved
    log.back=game.battle==before
  end)
  local scene=game.battle
  T.check(scene.evolution,"the scene stands in for the battle")
  local last=""
  for tick=1,30*120 do
    if log.evolved~=nil then break end
    scene:update(1/30)
    if scene.text~=last then last=scene.text log.texts[#log.texts+1]=scene.text end
    log.ticks=tick
    press(scene,tick,log)
  end
  T.check(log.evolved~=nil,"the scene ends")
  T.check(log.back,"and what it covered is back")
  return log
end
local function answer(scene)
  if scene.arrow then scene:keypressed("z") end
end
local function has(list,what)
  for i,v in ipairs(list) do if v==what then return i end end
end
local function clean(id,values) return (text:message(197,id,values,true):gsub("[\r\f]","")) end

do
  local r=record(155,14,{moves={33,43,52}})
  local p=player(r)
  local log=show(r,p,{cancel=true,battle=true},answer)
  T.check(log.evolved and r.species==156,"Cyndaquil evolves on screen")
  T.same({log.texts[1],log.texts[2],log.texts[3]},{clean(916),clean(917,"CYNDAQUIL"),clean(918,{"CYNDAQUIL","QUILAVA"})},
    "What? ... and Congratulations")
  T.same(log.music,{1011},"with its music")
  local cues=log.cues
  T.check(has(cues,"cry 155")<has(cues,1528) and has(cues,1528)<has(cues,1529) and has(cues,1529)<has(cues,1530)
    and has(cues,1530)<has(cues,1531) and has(cues,1531)<has(cues,"cry 156")
    and has(cues,"cry 156")<has(cues,"fanfare 1188"),"the sounds in their order")
  T.check(log.ticks>30*12 and log.ticks<30*40,"it takes its time: "..log.ticks/30)
  T.check(p.caught["156"],"the Pokédex has it")
end

do -- B stops it
  local r=record(155,14)
  local p=player(r)
  local log=show(r,p,{cancel=true,battle=true},function(scene)
    if scene.swing then scene:keypressed("x") else answer(scene) end
  end)
  T.check(log.evolved==false and r.species==155,"B stops it")
  T.eq(log.texts[#log.texts],clean(919,"CYNDAQUIL"),"and it says so")
  T.check(not p.caught["156"],"nothing new in the Pokédex")
  T.check(not has(log.cues,"fanfare 1188"),"and no congratulations")
  T.eq((Evolution.target(cart,p,r)),156,"it tries again at the next level")
  -- Neither A nor a touch does.
  log=show(r,p,{cancel=true,battle=true},function(scene)
    if scene.swing then scene:keypressed("z") scene:mousepressed(100,100,1) else answer(scene) end
  end)
  T.eq(r.species,156,"A and a touch don't")
  -- A stone can't be taken back.
  r=record(133,20)
  p=player(r)
  log=show(r,p,{item=84},function(scene)
    if scene.swing then scene:keypressed("x") else answer(scene) end
  end)
  T.eq(r.species,134,"B can't stop a stone")
  T.eq(log.texts[1],clean(915,"EEVEE"),"which leaves out the What?")
end

do -- a move of the new species, with four already
  -- Metapod knows Harden at level 7, Butterfree Confusion at 10.
  local function full() return record(11,10,{moves={33,81,106,45}}) end
  local r=full()
  local p=player(r)
  T.same(Roster.newMoves(cart,{species=12,level=10,moves={33}}),{93},"Butterfree learns Confusion at level 10")
  local log=show(r,p,{cancel=true},function(scene)
    if scene.panel then
      scene.panel.onClose(2)
    elseif scene.menu then scene:keypressed("z")
    else answer(scene) end
  end)
  T.same(r.moves,{33,93,106,45},"Confusion takes the place of String Shot")
  T.eq(r.pp["93"],Rules.move(cart,93,{}).maxPP or r.pp["93"],"with all its PP")
  T.check(has(log.cues,1510) and has(log.cues,"fanfare 1184"),"poof, and its fanfare")
  T.check(has(log.texts,clean(1202,{"METAPOD","Confusion"})) or has(log.texts,clean(1202,{"BUTTERFREE","Confusion"})),
    "it learned Confusion")
  r=full()
  p=player(r)
  local asked=0
  show(r,p,{cancel=true},function(scene)
    if scene.menu and not scene.pressed then
      asked=asked+1
      -- No, don't forget one. Yes, stop learning.
      scene:keypressed(asked==1 and "x" or "z")
    else answer(scene) end
  end)
  T.same({r.species,r.moves},{12,{33,81,106,45}},"it can also do without")
  T.eq(asked,2,"after two questions")
end

-- ------- after a battle: everyone who gained a level, in the order of the party
do
  local p=player(record(155,14),record(16,18),record(152,16),record(158,18))
  local done=0
  Evolution.afterBattle(nil,cart,p,{[1]=true,[2]=true,[4]=true},function() done=done+1 end)
  T.same({p.party[1].species,p.party[2].species,p.party[3].species,p.party[4].species,done},{156,17,152,159,1},
    "only those with a new level")
end
T.finish()
