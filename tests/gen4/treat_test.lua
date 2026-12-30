-- What items do on the party screen, from the Bag and back, step by step.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/treat_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold items on the party screen")
local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=require("tests.gen4.support.screens").love()
require("src.core.Input"):init()
local bare=require("tests.gen4.support.bag")
local Dialogue=require("src.core.game4.Dialogue")
local Identity=require("src.core.game4.Identity")
local Inventory=require("src.core.game4.Inventory")
local Party=require("src.core.game4.Party")
local Roster=require("src.core.game4.battle.Roster")
local text=Dialogue.new(cart)

local function record(species,level,moves,fields)
  local r={species=species,level=level,moves=moves or {33},pid=0,friendship=100,pp={},ot="Ethan",otId=1}
  Identity.prepare(cart,r)
  Roster.store(r,Roster.mon(cart,r))
  for k,v in pairs(fields or {}) do r[k]=v end
  return r
end
local function setup(party,items)
  local p={name="Ethan",trainerId=1,map=33,x=1,z=1,flags={},settings={2,1,0},party=party,box={},seen={},caught={},inventory={}}
  for id,n in pairs(items) do p.inventory[tostring(id)]=n end
  local log={music={},cues={},said={},pages={},hp={}}
  local audio={effect=function(_,cue) log.cues[#log.cues+1]=cue end,
    fanfare=function(_,cue) log.cues[#log.cues+1]="fanfare "..cue end,
    cry=function() end,play=function(_,name) log.music[#log.music+1]=name end,stopMusic=function() end}
  return p,{cart=cart,player=p,audio=audio,dialogue=text,hud={}},log
end
local function heard(log,cue)
  local n=0
  for _,one in ipairs(log.cues) do if one==cue then n=n+1 end end
  return n
end
-- Chooses an item in the Bag and USE, and says yes to a machine.
local function open(game,id)
  local bag=bare({cart=cart,player=game.player,messages=text,game=game,audio=game.audio,items={id},
    pocket=Inventory.pocket(id),onClose=function() end})
  bag:keypressed("z") bag:keypressed("z")
  if Inventory.move(id) then for _=1,4 do if not bag.party then bag:keypressed("z") end end end
  return bag
end
-- Uses it on the one at that place. press(errand,log) answers what comes; no
-- answer means A for whatever is up.
local function use(party,id,at,press,count)
  local p,game,log=setup(party,{[id]=count or 1})
  local bag=open(game,id)
  log.party=bag.party
  T.check(bag.party,"the party for item "..id)
  if not bag.party.errand then
    bag.party.cursor=at
    bag:keypressed("z")
  end
  local shown
  for frame=1,60*90 do
    if game.battle then
      log.scene=game.battle
      T.check(not bag.party,"the scene has the screen to itself")
      game.battle:update(1/30)
      if game.battle and game.battle.arrow then game.battle:keypressed("z") end
    elseif not bag.party then log.frames=frame break
    else
      local errand=bag.party.errand
      if not errand then log.again=true break end
      local message=errand.message
      if message and message~=shown then
        shown=message
        log.said[#log.said+1]=message.text:gsub("\n"," ")
      end
      local mon=bag.party.mons[bag.party.cursor]
      if mon and mon.hp~=log.hp[#log.hp] then log.hp[#log.hp+1]=mon.hp end
      if errand.stats then log.pages[errand.stats.old and 1 or 2]=errand.stats.new end
      if not (press and press(errand,log,bag.party)) and not bag.party.buttons then
        if message and message.shown and message.shown>=#message.text or errand.stats then bag:keypressed("z") end
      end
      bag:update(1/30)
      if bag.party and frame%20==0 then bag:draw() end
    end
  end
  T.eq(bag.party==nil or log.again==true,true,"back again")
  log.bag=bag
  return log,p
end
local function says(log,id,values)
  local want=text:message(300,id,values,true):match("^[^\r\f]+"):gsub("\n"," ")
  for i,line in ipairs(log.said) do if line==want then return i end end
end

-- ------- medicine
do
  local r=record(155,20)
  local full=r.maxHp
  r.hp=5
  local log,p=use({r},17,1)
  local gained=math.min(20,full-5)
  T.eq(r.hp,5+gained,"a Potion")
  T.check(says(log,65,{"CYNDAQUIL",tostring(gained)}),"says how much: "..table.concat(log.said,"/"))
  T.eq(#log.hp,gained+1,"the HP go up one by one")
  T.check(log.frames>2*gained,"with two frames of the screen for each")
  T.eq(heard(log,1516),1,"and with its sound")
  T.eq(Inventory.count(p,17),0,"it is used up")

  r.hp=full
  log,p=use({r},17,1)
  T.check(says(log,102) and Inventory.count(p,17)==1,"nothing to heal")

  r.hp,r.status=0,nil
  log=use({r},28,1)
  T.eq(r.hp,math.floor(full/2),"a Revive")
  T.check(says(log,71,{"CYNDAQUIL"}),"it recovered from fainting, and nothing about HP")

  r.hp,r.status=full,"poison"
  log=use({r},23,1)
  T.check(not r.status and says(log,72,{"CYNDAQUIL"}),"a Full Restore for the poison alone")
  r.hp,r.status=full-7,"poison"
  log=use({r},23,1)
  T.check(not r.status and says(log,65,{"CYNDAQUIL","7"}),"and for both it tells the HP")

  for id,row in pairs({[18]={"poison",66},[19]={"burn",68},[20]={"freeze",69},[21]={"sleep",92},[22]={"paralyze",67}}) do
    r.hp,r.status=full,row[1]
    log=use({r},id,1)
    T.check(not r.status and says(log,row[2],{"CYNDAQUIL"}),"what cures "..row[1])
  end
  -- An Egg gets nothing.
  local egg=record(175,1,{33},{egg=true})
  local q,game,cues=setup({egg},{[17]=1})
  local bag=open(game,17)
  bag:keypressed("z")
  T.check(bag.party and not bag.party.errand and heard(cues,1522)==1,"an Egg is refused with a buzz")
  bag:keypressed("x")
  T.check(not bag.party and Inventory.count(q,17)==1,"B leads back to the Bag")
end

-- ------- Sacred Ash
do
  local a,b,c=record(155,10),record(16,10),record(19,10)
  local egg=record(175,1,{33},{egg=true})
  a.hp,c.hp=0,0
  b.hp=3
  egg.hp=0
  local log,p=use({a,b,egg,c},44,1)
  T.same({a.hp,b.hp,egg.hp,c.hp},{a.maxHp,3,0,c.maxHp},"those who have fainted are well again")
  T.check(says(log,71,{"CYNDAQUIL"}) and says(log,71,{"RATTATA"}),"one after another")
  T.eq(Inventory.count(p,44),0,"for one Sacred Ash")
  T.eq(log.party.cursor,4,"the cursor is on the last of them")
  log,p=use({a,b},44,1)
  T.check(says(log,102) and Inventory.count(p,44)==1,"nobody needs it")
end

-- ------- PP
do
  local r=record(155,20,{33,43})
  r.pp["33"],r.pp["43"]=1,30
  local function second(_,_,party)
    if party.buttons and party.choice==1 then party:keypressed("down") return true end
    if party.buttons then party:keypressed("z") return true end
  end
  local function first(_,_,party) if party.buttons then party:keypressed("z") return true end end
  local log,p=use({r},38,1,first)
  T.eq(r.pp["33"],11,"an Ether")
  T.check(says(log,70),"says so")
  log,p=use({r},38,1,second)
  T.check(says(log,102) and Inventory.count(p,38)==1,"nothing for the other move")
  log=use({r},51,1,second)
  T.check(r.ppUps["43"]==1 and says(log,73,{text:message(750,43)}),"PP Up names the move")
  log,p=use({r},38,1,function(_,_,party) if party.buttons then party:keypressed("x") return true end end)
  T.check(log.again and Inventory.count(p,38)==1,"QUIT asks for a Pokémon again")
  T.eq(log.party.buttons,nil,"without the moves")
end

-- ------- vitamins and the Berries against them
do
  local onix=record(95,20)
  local log=use({onix},46,1)
  T.check(says(log,76,{"ONIX",text:message(443,1)}) and onix.evs[2]==10,"Protein raises the base Attack by ten")
  onix.friendship=80
  log=use({onix},170,1)
  T.check(says(log,104,{"ONIX",text:message(443,1)}),"a Kelpsy Berry takes it away again and makes friends")
  T.eq(heard(log,1516),0,"without a sound")
  log=use({onix},170,1)
  T.check(says(log,106,{"ONIX",text:message(443,1)}),"a second one only makes friends")
  onix.friendship=255
  local p
  log,p=use({onix},170,1)
  T.check(says(log,102) and Inventory.count(p,170)==1,"a third does nothing and stays in the Bag")
end

-- ------- machines
do
  local rock=425
  local quilava,pidgey=record(156,20,{33,43,52}),record(16,20,{33})
  local egg=record(175,1,{33},{egg=true})
  local p,game=setup({quilava,pidgey,egg},{[rock]=1})
  local party=Party.new(cart,p,function() end,function() end,34,rock)
  party.game=game
  T.same(party.compat,{158,159,159},"ABLE and UNABLE")
  quilava.moves[4]=249
  T.eq(Party.new(cart,p,function() end,function() end,34,rock).compat[1],160,"LEARNED")
  T.eq(Party.new(cart,p,function() end,function() end,33,17).compat,nil,"but HP for medicine")
  quilava.moves[4]=nil
  local log
  log,p=use({quilava,pidgey},rock,1)
  T.check(quilava.moves[4]==249 and says(log,62,{"QUILAVA",text:message(750,249)}),"it learned Rock Smash")
  T.eq(heard(log,"fanfare 1184"),1,"with the fanfare")
  T.eq(Inventory.count(p,rock),1,"and the HM stays")
  log=use({quilava,pidgey},rock,1)
  T.check(says(log,64,{"QUILAVA",text:message(750,249)}),"it knows that already")
  log=use({quilava,pidgey},rock,2)
  T.check(says(log,63,{"PIDGEY",text:message(750,249)}),"and Pidgey can't learn it")
  -- Four moves. No, no, yes and nothing chosen, no and yes.
  local roost=378
  T.eq(Inventory.move(roost),355,"Roost is TM51")
  local full=record(16,20,{33,28,16,17})
  local answers,covers={false,false,true,true},{5}
  local function press(errand)
    if errand.cover then
      errand.cover.onClose=nil
      local slot=table.remove(covers,1)
      errand.cover:pickForTest(slot)
      return true
    elseif errand.prompt then
      if errand.prompt.lit and not errand.answered then
        errand.answered=errand.prompt
        errand:action(table.remove(answers,1) and "z" or "x")
      end
      return true
    end
    errand.answered=nil
  end
  local Forget=require("src.core.game4.ForgetMove")
  local before=Forget.new
  Forget.new=function(_,r,move,done)
    return {record=r,move=move,update=function() end,draw=function() end,pickForTest=function(_,slot) done(slot) end}
  end
  log,p=use({full},roost,1,press)
  local values={"PIDGEY",text:message(750,355)}
  T.same(full.moves,{33,28,16,17},"it can do without")
  T.check(says(log,53,values) and says(log,56,values) and says(log,60) and says(log,59,values),
    "the questions go round: "..table.concat(log.said,"/"))
  T.eq(Inventory.count(p,roost),1,"the TM is still there")
  answers,covers={true},{2}
  log,p=use({full},roost,1,press)
  T.same(full.moves,{33,355,16,17},"Roost for Sand-Attack")
  T.check(says(log,62,values) and heard(log,1510)==1,"with a poof")
  T.eq(Inventory.count(p,roost),0,"and the TM is used up")
  Forget.new=before
end

-- ------- a Rare Candy and stones
do
  local r=record(16,4,{33})
  local log,p=use({r},50,1)
  T.same({r.level,Inventory.count(p,50)},{5,0},"a Rare Candy")
  T.eq(says(log,177,{"PIDGEY","5"}),1,"Pidgey was elevated to level 5")
  T.check(log.pages[1] and log.pages[2],"both pages of numbers")
  T.check(says(log,178,{"PIDGEY","Sand-Attack"}),"it learned Sand-Attack: "..table.concat(log.said," / "))
  T.same(r.moves,{33,28},"and has it")
  T.check(not log.scene and #log.music==0,"no evolution, no change of music")
  r=record(155,13,{33,43})
  log=use({r},50,1)
  T.same({r.level,r.species},{14,156},"Cyndaquil evolves by candy")
  T.check(log.scene.opts.cancel and not log.scene.opts.battle,"B could stop it")
  T.eq(log.music[#log.music],33,"the Route has its music back")
  log,p=use({record(155,100,{33})},50,1)
  T.check(says(log,102) and Inventory.count(p,50)==1,"no candy at level 100")

  local eevee,cyndaquil=record(133,20,{33}),record(155,20,{33})
  local q=setup({eevee,cyndaquil},{[83]=1})
  T.same(Party.new(cart,q,function() end,function() end,33,83).compat,{161,162},"ABLE and UNABLE for a stone")
  log,p=use({eevee,cyndaquil},83,1)
  T.same({eevee.species,Inventory.count(p,83)},{135,0},"a Thunderstone")
  T.check(not log.scene.opts.cancel,"which B can't stop")
  log,p=use({eevee,cyndaquil},83,2)
  T.check(says(log,102) and Inventory.count(p,83)==1,"nothing for Cyndaquil")
end
T.finish()
