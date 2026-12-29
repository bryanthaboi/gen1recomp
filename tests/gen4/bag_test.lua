local Bag = require("src.core.game4.Bag")
local Actors = require("src.core.game4.Actors")
local S = require("tests.harness").suite("HeartGold field bag")
local closed = false
local function close() closed = true end
local function skip() end
local fake = setmetatable({pocket=1, selection=1, items={}, onClose=close, selections={}},Bag)
for i=1,8 do fake.selections[i] = {mesh={setTexture=skip}} end
fake:keypressed("l")
S.eq(fake.pocket,8,"L wraps to the key items")
fake:keypressed("r")
S.eq(fake.pocket,1,"and R to the items")
fake:mousepressed(511,63,1)
S.eq(fake.pocket,8,"last tab in doubled screen coordinates")
fake:mousepressed(0,64,1)
S.eq(fake.pocket,8,"trainer view is outside tabs")
fake:mousepressed(383,336,1)
S.check(not closed,"footer outside cancel")
fake:mousepressed(384,336,1)
S.check(closed,"touch cancel")
closed = false
for _,key in ipairs({"right","down","down"}) do fake:keypressed(key) end
S.eq(fake.at,"cancel","CANCEL is below the right column")
fake:keypressed("z")
S.check(closed,"keyboard cancel")

local rom = os.getenv("HEARTGOLD_ROM")
if rom then
  local f = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local previous = love
  local function dummy()
    return {setFilter=skip, setWrap=skip, setPixel=skip, release=skip,
      setTexture=function(self,t) self.texture=t end, send=skip}
  end
  love = {image={newImageData=dummy}, graphics={
    newShader=dummy, newImage=dummy, newMesh=dummy, newQuad=dummy,
    push=skip, pop=skip, draw=skip, translate=skip, rectangle=skip, setColor=skip, clear=skip,
    setDepthMode=skip, setShader=skip, getColor=function() return 1,1,1,1 end,
  }}
  for _, sprite in ipairs({Actors.male,Actors.female}) do
    local bag = Bag.new(cart,{sprite=sprite},close)
    S.eq(#bag.model,sprite==Actors.male and 12 or 11,"trainer meshes including ground shadow")
    S.eq(#bag.effects,8,"each pocket has an animated highlight")
    for i=1,8 do
      bag:mousepressed(i*64-32,32,1)
      bag:update(6/30)
      S.check(bag.from or i==1,"still on the way")
      bag:update(1/30)
      bag:draw()
      S.eq(bag.pocket,i,"touch tab "..i)
      S.same(bag.camera,bag.views[i],"camera arrives after seven frames")
      S.check(#bag.font:wrap(bag.labels[i],216)<=3,"pocket description fits")
      for j, part in pairs(bag.selections) do
        assert(part.mesh.texture == (i==j and part.active or part.normal))
      end
    end
  end
  -- What a Pokémon can hold: TMs, but no HMs, key items or Kurt's Balls.
  local Inventory = require("src.core.game4.Inventory")
  local wrong = 0
  for id=328,419 do if not Inventory.holdable(cart,id) then wrong=wrong+1 end end
  for id=420,427 do if Inventory.holdable(cart,id) then wrong=wrong+1 end end
  for id=492,500 do if Inventory.holdable(cart,id) then wrong=wrong+1 end end
  S.eq(wrong,0,"machines and Balls")
  S.check(Inventory.holdable(cart,4) and Inventory.holdable(cart,17) and not Inventory.holdable(cart,468),
    "other items")
  local Roster = require("src.core.game4.battle.Roster")
  local function player(moves,items)
    local p = {name="T",trainerId=1,sprite=0,seen={},caught={},box={},inventory=items,
      party={{species=95,level=20,moves=moves,pp={}}}}
    Roster.prepare(cart,p)
    return p
  end
  local function open(p,pocket,recipient)
    local bag = Bag.new(cart,p,close,recipient)
    if not recipient or bag.pocket~=pocket then bag:select(pocket) end
    bag:keypressed("z")
    return bag
  end
  -- From the storage system it goes over right here.
  local p = player({33},{["332"]=2,["420"]=1})
  local bag = open(p,4,p.party[1])
  S.eq(bag.notice,bag.messages:message(300,107,{"ONIX",Inventory.name(cart,332)}),"a TM can be given")
  S.eq(p.party[1].item,332,"it holds the TM")
  S.eq(Inventory.count(p,332),1,"which has left the Bag")
  S.same(p.party[1].moves,{33},"and teaches nothing")
  S.eq(Roster.mon(cart,p.party[1]).maxHp,p.party[1].maxHp,"a held TM changes nothing in battle")
  bag = open(p,4)
  S.same(bag.actions,{0,false,3,false,8},"USE and GIVE have their own places, and TMs can't be moved or thrown away")
  bag:keypressed("down")
  S.eq(bag.choice,3,"GIVE is under USE")
  bag:keypressed("z")
  S.check(bag.party and not bag.question,"and asks who gets it, not whether to teach it")
  p.inventory["332"] = nil
  bag = open(p,4,p.party[1])
  S.eq(bag.notice,bag.messages:message(10,47,Inventory.name(cart,420)),"an HM can't be given")
  p = player({33},{["492"]=1})
  bag = open(p,3,p.party[1])
  S.check(bag.notice and not bag.actions,"nor a Fast Ball")
  -- An item without a use has no USE, and A does nothing on the empty place.
  p = player({33},{["92"]=1})
  bag = open(p,1)
  S.same(bag.actions,{false,1,3,75,8},"a Nugget can't be used")
  bag:keypressed("z")
  S.check(bag.actions and bag.choice==1,"the cursor starts there all the same")
  for _,step in ipairs({{"left",2},{"down",4},{"right",5},{"up",5},{"left",4},{"left",3},{"left",5},{"right",3},{"up",1}}) do
    bag:keypressed(step[1])
    S.eq(bag.choice,step[2],"the way around the menu, "..step[1])
  end

  -- The Escape Rope, in Sprout Tower: not with someone along, nor as a Rocket.
  for _,row in ipairs({{"2401",118},{"2409",119},{}}) do
    p = player({33},{["78"]=1})
    p.map,p.x,p.z,p.flags,p.ropeExit = 156,15,27,{},{map=73,x=487,z=236}
    if row[1] then p.flags[row[1]] = true end
    bag = open(p,1)
    bag:keypressed("z")
    S.eq(bag.notice,row[2] and bag.messages:message(10,row[2],"T") or nil,"the Rope's refusal "..tostring(row[1]))
    S.eq(Inventory.count(p,78),row[1] and 1 or 0,"the Rope "..(row[1] and "stays" or "is used"))
  end

  -- The Black and the White Flute can be used over and over.
  for id,line in pairs({[68]=65,[69]=64}) do
    p = player({33},{[tostring(id)]=1})
    bag = open(p,1)
    bag:keypressed("z")
    local first=bag.notice
    bag:keypressed("z")
    S.eq(first.." "..bag.notice,bag.messages:message(10,line,{"T",Inventory.name(cart,id)}),"what Flute "..id.." does")
    S.check(p.flute==id-67 and Inventory.count(p,id)==1,"and it stays in the Bag")
  end

  -- Moves from any of the eight Hidden Machines stay.
  local locked = {}
  for move=1,467 do if Inventory.locked(move) then locked[#locked+1]=move end end
  S.same(locked,{15,19,57,70,127,249,250,431},"the eight moves")
  local differ = 0
  for move=1,467 do
    local record = {species=155,level=20,moves={move},pp={}}
    if Roster.replace(cart,record,1,move==98 and 33 or 98)==Inventory.locked(move) then differ=differ+1 end
  end
  S.eq(differ,0,"battles protect the same ones")
  p = player({33,250,20,88},{["332"]=1})
  S.check(not Roster.replace(cart,p.party[1],2,29),"Whirlpool can't be forgotten")
  local Commands = require("src.core.game4.field.Commands")
  local script = {p=p,cart=cart,vars={},game={dialogue=bag.messages},flush=skip,
    get=function(self,v) return self.vars[v] or v end,set=function(self,v,x) self.vars[v]=x end}
  Commands.run(script,139,nil,0,1,29)
  S.check(p.party[1].moves[2]==250 and p.party[1].pp["29"]==nil,"nor at the tutor")
  Commands.run(script,139,nil,0,0,29)
  S.check(p.party[1].moves[1]==29 and p.party[1].pp["29"]==15,"who teaches in place of another")

  -- src/application/bag/bag_app_display.c:403
  do
    local bag=Bag.new(cart,player({1},{["77"]=3,["78"]=12,["328"]=1,["420"]=1}),close)
    local Font=require("src.core.game4.Font")
    local draw,said=Font.draw,nil
    Font.draw=function(_,text,x,y,ink) said[text]={x,y,ink} end
    local function look() said={} bag:draw() return said end
    local function shade(at,which) return math.floor(at[3][which][1]*31+0.5) end
    bag.game={dualScreen=true,screen=skip}
    local shown=look()
    S.eq(shade(shown.CANCEL,"shadow"),0,"the buttons have black shadows")
    S.eq(shade(shown["Max Repel"],"color"),2,"the items have the ink of the Bag")
    bag.moving=77
    shown=look()
    S.same({shown["Max Repel"][2],shown["Escape Rope"][2]},{40,56},"the others are one line lower while one moves")
    bag.moving=nil
    bag.items,bag.pocket=Inventory.list(bag.player,4),4
    shown=look()
    S.check(shown["Focus Punch"] and shown.Cut and not shown.TM01 and not shown.HM01,"machines have the names of their moves")
    Font.draw=draw
  end
  love = previous
end
S.finish()
