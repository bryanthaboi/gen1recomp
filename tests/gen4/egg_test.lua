-- luajit tests/gen4/egg_test.lua
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/egg_test.lua
local T = require("tests.harness").suite("HeartGold Eggs")
local Egg = require("src.core.game4.field.Egg")
local ordinary, holiday = {month=6,day=1}, {month=12,day=25}

-- Invented species: only the gender ratio, cycles and ability are read.
local cycles, ratio, ability = {[1]=3,[2]=10,[3]=1}, {[1]=127,[2]=255,[3]=254}, {[1]=1,[2]=49,[3]=40}
local fake = {member=function(_,_,species)
  local b = {}
  for i = 1, 44 do b[i] = 0 end
  b[17], b[18], b[23] = ratio[species], cycles[species], ability[species]
  return string.char(unpack(b))
end}

local function walk(p, date, cart)
  local n = 0
  repeat n = n+1 until Egg.step(cart or fake,p,date or ordinary) or n > 20000
  return n
end
local function party(...) return {party={...},box={}} end

-- Cycle arithmetic.
local egg = {species=1,egg=true,eggCycles=3}
local p = party({species=1},egg)
for _ = 1, 254 do Egg.step(fake,p,ordinary) end
T.eq(egg.eggCycles,3,"a cycle is not finished on step 254")
Egg.step(fake,p,ordinary)
T.check(egg.eggCycles==2 and p.eggSteps==0,"step 255 finishes the cycle")
T.eq(walk(p),255*3,"an Egg opens at the end of the cycle after its count reaches zero")
T.eq(egg.eggCycles,0,"a due Egg stays at zero")
T.check(Egg.due(p)==egg,"the due Egg is found")
T.eq(walk(p),255,"an unopened Egg is due again one cycle later")
T.eq(walk(party({species=1},{species=1,egg=true,eggCycles=3}),holiday),230*4,"cycles are shorter on a listed day")
T.eq(walk(party({species=1},{species=1,egg=true,eggCycles=3}),{month=1,day=12}),230*4,"12 January is the first listed day")
T.eq(walk(party({species=1},{species=1,egg=true,eggCycles=3}),{month=1,day=1}),255*4,"1 January is an ordinary day")
p = party({species=1},{species=1,egg=true,eggCycles=1})
p.eggSteps = 240
T.eq(walk(p,holiday),16+230*2,"a listed day that starts past step 230 wraps the counter")

-- Partners that warm the Egg.
T.eq(walk(party({species=2},{species=1,egg=true,eggCycles=10})),255*6,"Flame Body takes two cycles at a time")
T.eq(walk(party({species=3},{species=1,egg=true,eggCycles=3})),255*3,"Magma Armor never takes an Egg below zero")
T.eq(walk(party({species=1},{species=2,egg=true,eggCycles=10})),255*11,"an Egg does not warm itself")
T.eq(walk(party({species=1,ability=49},{species=1,egg=true,eggCycles=10})),255*6,"a traded partner's own ability counts")

-- Several Eggs open one at a time, first in the party first.
local a, b = {species=1,egg=true,eggCycles=1}, {species=1,egg=true,eggCycles=1}
p = party({species=1},a,b)
walk(p)
T.check(Egg.due(p)==a and b.eggCycles==0,"two Eggs can be due together")
a.egg, a.eggCycles = nil, nil
T.check(Egg.due(p)==b,"the second Egg is still due")
T.eq(walk(p),255,"and opens a cycle later")

-- Only the party's Eggs count down.
p = party({species=1})
p.box[1] = {species=1,egg=true,eggCycles=3}
for _ = 1, 255*5 do Egg.step(fake,p,ordinary) end
T.eq(p.box[1].eggCycles,3,"an Egg in a Box waits")

-- Old and damaged saves.
p = {party={{species=1},{species=1,egg=true}},box={{species=2,egg=true}}}
Egg.prepare(fake,p)
T.check(p.party[2].eggCycles==3 and p.box[1].eggCycles==10 and p.eggSteps==0,"old Eggs start their full count")
T.eq(p.box[1].gender,2,"gender comes from the species")
T.eq(p.party[1].eggCycles,nil,"Pokémon are left alone")
local pid = p.party[2].pid
p.party[2].eggCycles, p.eggSteps = 1, 77
Egg.prepare(fake,p)
T.check(p.party[2].eggCycles==1 and p.eggSteps==77 and p.party[2].pid==pid,"progress survives a second Continue")
for _, bad in ipairs({-1,1.5,256,"3",0/0}) do
  p.party[2].eggCycles, p.eggSteps = bad, bad
  Egg.prepare(fake,p)
  T.check(p.party[2].eggCycles==3 and p.eggSteps==0,"repairs "..tostring(bad))
end
T.eq(Egg.hatch({player=p},error),nil,"no screen without a due Egg")

local rom = os.getenv("HEARTGOLD_ROM")
if rom and rom ~= "" then
  local f = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local Roster = require("src.core.game4.battle.Roster")
  local function player()
    local q = {map=74,starter=155,name="Ethan",party={{species=155,isStarter=true,level=14}},
      box={},flags={},vars={},settings={1,0,0,0,0,0}}
    Roster.prepare(cart,q)
    return q
  end

  p = player()
  local togepi = Egg.give(cart,p,175,"togepi")
  T.check(togepi.egg and togepi.eggCycles==10 and togepi.hp==togepi.maxHp,"Mr. Pokémon's Egg")
  T.eq(table.concat(togepi.moves,","),"45,204,326","it knows Growl, Charm and Extrasensory")
  T.eq(p.seen["175"],nil,"an Egg is not in the Pokédex")
  -- Save and Continue at every fifth of the way.
  local n, due = 0, false
  while not due do
    n = n+1
    due = Egg.step(cart,p,ordinary)
    if n%561==0 then Roster.prepare(cart,p); Egg.prepare(cart,p) end
  end
  T.eq(n,2805,"Togepi opens after 2,805 steps, with Continues on the way")

  -- The Egg in a save from the approved build.
  local old = player()
  old.party[2] = {species=175,level=1,egg=true}
  Roster.prepare(cart,old)
  T.eq(old.party[2].moves[3],nil,"old Eggs lack the gift move")
  Egg.prepare(cart,old)
  Roster.prepare(cart,old)
  T.eq(table.concat(old.party[2].moves,","),"45,204,326","and get it back")
  T.check(old.party[2].gift=="togepi" and old.party[2].eggCycles==10,"an old Togepi Egg is Mr. Pokémon's")
  T.eq(old.party[2].pp["326"],30,"with full PP")

  -- GiveEgg uses the script's gift location. A full party gets nothing.
  local primo = player()
  local mareep = Egg.give(cart,primo,179,nil,14)
  T.check(mareep.eggLocation==2014 and mareep.gift==nil and mareep.eggCycles==20,"another gift Egg")
  for _ = 3, 6 do Egg.give(cart,primo,194) end
  T.eq(Egg.give(cart,primo,175,"togepi"),nil,"no Egg for a full party")
  -- A bred Egg brings its own personality, values and moves.
  local bred = {species=179,pid=0x12345601,iv=31,moves={33,45,86},form=0}
  T.eq(Egg.receive(cart,primo,bred),nil,"no bred Egg for a full party either")
  T.check(not bred.egg and #primo.party==6,"and the Day Care still has it, unchanged")
  primo.party[6] = nil
  local mine = Egg.receive(cart,primo,bred)
  T.check(mine==bred and primo.party[6]==bred and bred.egg and bred.level==1 and bred.eggCycles==20,"a bred Egg joins the party")
  T.check(bred.pid==0x12345601 and bred.gender==1 and bred.eggLocation==2000,"its personality is kept, and it came from the Day-Care Couple")
  T.check(bred.iv==31 and table.concat(bred.moves,",")=="33,45,86","with its values and moves")
  T.eq(primo.caught["179"],nil,"an Egg is not in the Pokédex")
  Egg.open(cart,primo,bred)
  T.check(not bred.egg and bred.pid==0x12345601 and bred.iv==31 and bred.moves[3]==86 and primo.caught["179"],"hatching keeps them and registers it")
  T.eq(#primo.party,6,"the party stays at six")

  -- The screen, with every drawing call checked but no GPU.
  local original = love
  local function noop() end
  local drawn = {}
  local function resource(w,h,fmt,bytes)
    if bytes and type(w)=="number" then assert(#bytes==w*h*4) end
    return {setPixel=noop,setFilter=noop,setWrap=noop,release=noop}
  end
  love = {image={newImageData=resource},graphics={newImage=resource,
    newQuad=function(...) return {...} end,getColor=function() return 1,1,1,1 end,
    draw=function(image,x,y) assert(image); drawn[#drawn+1]={x,y} end,
    setColor=function(r,g2,b2) assert(type(r)=="table" or r>=0 and r<=1 and g2 and b2) end,
    push=noop,pop=noop,origin=noop,scale=noop,translate=noop,rectangle=noop}}
  local function scene(record, choice, dual, quiet)
    local log, names = {}, 0
    local cry, song = 0, 0
    local game = {cart=cart,player=p,dualScreen=dual,screens={}}
    function game:effect(id) log[#log+1] = id end
    function game:screen(i) self.screens[i] = true end
    function game:field() self.fields = (self.fields or 0)+1 end
    function game:naming(kind,mon,after)
      assert(kind=="pokemon" and mon==record and not mon.egg and not self.pc)
      names = names+1
      after("Pip")
    end
    game.dialogue = require("src.core.game4.Dialogue").new(cart)
    game.hud = {message=function(_,text) log.text=text end,yesNo=function(_,no) log.no=no end}
    game.audio = {effect=function(_,id) return game:effect(id) end,play=function(_,id) log.music=id end}
    if not quiet then
      function game.audio:cry(id) cry = 20; log.cry = id end
      function game.audio:cryPlaying() cry = cry-1; return cry > 0 end
      function game.audio:fanfare(id) song = 40; log.fanfare = id end
      function game.audio:fanfarePlaying() song = song-1; return song > 0 end
      function game.audio:stopMusic() log.stopped = true end
      function game.audio:ambient() end
    end
    local finished = 0
    game.pc = Egg.hatch(game,function() finished = finished+1 end)
    local screen, ticks = game.pc, 0
    while game.pc do
      ticks = ticks+1
      assert(ticks < 3000, "the scene never ends")
      screen:update(1/30)
      if game.pc then
        assert(record.egg,"the save changed before the Egg was open")
        screen:draw()
        if screen.choice and not screen.pressed then
          log.asked = log.text
          if choice=="touch" then screen:pointer(128,120)
          elseif choice=="buttons" then screen:pointer(230,130)
          else for key in choice:gmatch("%S+") do screen:action(key) end end
        end
      end
    end
    screen:update(1)
    return {game=game,log=log,ticks=ticks,finished=finished,names=names}
  end
  local r = scene(togepi,"down up z",false)
  T.eq(r.finished,1,"the event resumes once")
  T.check(r.names==1 and togepi.nickname=="Pip","Yes opens the naming screen")
  T.eq(require("src.core.game4.Records").get(p,12),1,"a hatched Egg is counted")
  T.eq(r.log.asked,"Would you like to nickname the newly hatched TOGEPI?","the cartridge's question")
  T.check(r.log.cry==175 and r.log.fanfare==1188 and r.log.stopped,"cry and fanfare")
  T.eq(r.log.music,74,"the map's song returns")
  T.check(r.game.fields==6 and r.game.fade>0,"fades out of and back into the field")
  local cracks, bursts = 0, 0
  for _,id in ipairs(r.log) do
    if id==1812 then cracks=cracks+1 elseif id==1799 then bursts=bursts+1 end
  end
  T.check(cracks==4 and bursts==1,"four cracks and a burst")
  T.check(not togepi.egg and togepi.eggCycles==nil and togepi.level==1 and togepi.hp==togepi.maxHp,"a healthy level 1 Pokémon")
  T.check(togepi.friendship==120 and togepi.experience==0,"hatched friendship")
  T.check(p.seen["175"] and p.caught["175"] and p.flags["2435"],"Pokédex and Elm's flag")
  T.check(togepi.eggLocation==2013 and togepi.metLocation==129,"remembers where it came from and hatched")
  T.eq(Egg.due(p),nil,"it cannot hatch twice")
  local later = false
  for _ = 1, 3000 do later = later or Egg.step(cart,p,ordinary) end
  T.check(not later,"no second event")
  T.eq(Roster.first(p),1,"the partner still leads")

  for _,case in ipairs({{"down z",false},{"x",false,true},{"touch",true},{"buttons",false}}) do
    p = player()
    local record = Egg.give(cart,p,179,nil,14)
    record.eggCycles = 0
    r = scene(record,case[1],case[2],case[3])
    T.check(r.names==0 and record.nickname==nil and r.finished==1 and not record.egg,"No keeps the species name: "..case[1])
    T.eq(p.flags["2435"],nil,"Elm only wants the Violet Egg's Pokémon")
    if case[2] then T.check(r.game.screens[1] and r.game.screens[2],"both screens are drawn") end
  end

  -- An Egg ahead of a fainted partner becomes the one that can walk behind.
  p = player()
  p.party[1].hp = 0
  local lead = Egg.give(cart,p,175,"togepi")
  lead.eggCycles = 0
  T.eq(Roster.first(p),nil,"an Egg cannot battle")
  Egg.open(cart,p,lead)
  T.eq(Roster.first(p),2,"its Pokémon can")
  love = original
end
T.finish()
