-- The key items that open something of their own, and TRASH and MOVE.
local T=require("tests.harness").suite("HeartGold key items")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish() return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local noop=function() end
local down,held,at={},nil,nil
local function dummy() return {setFilter=noop,setWrap=noop,setPixel=noop,release=noop,setTexture=noop,send=noop,setMatrix=noop,
  getWidth=function() return 8 end,getHeight=function() return 8 end} end
love={image={newImageData=dummy},math={newTransform=dummy},mouse={isDown=function() return at~=nil end,
  getPosition=function() return at[1]*2,at[2]*2 end},
  graphics=setmetatable({newImage=dummy,newMesh=dummy,newShader=dummy,newQuad=dummy,newCanvas=dummy,
    getColor=function() return 1,1,1,1 end,getDimensions=function() return 512,384 end,getWidth=function() return 512 end,
    getHeight=function() return 384 end},{__index=function() return noop end})}
local Input=require("src.core.Input")
Input.isDown=function(_,key) return down[key] or false end
local Preferences=require("src.core.game4.Preferences")
Preferences.touch=function(x,y) return x,y end
local Bag=require("src.core.game4.Bag")
local Dowsing=require("src.core.game4.field.Dowsing")
local Inventory=require("src.core.game4.Inventory")
local Registered=require("src.core.game4.field.Registered")
local Roster=require("src.core.game4.battle.Roster")
local dialogue=require("src.core.game4.Dialogue").new(cart)
local Font=require("src.core.game4.Font")

local heard={}
local audio={effect=function(_,id,pitch) heard[#heard+1]={id,pitch} return true end,stopEffect=noop,cry=noop,
  cryPlaying=function() return false end}
local function player(items)
  local q={name="ETHAN",sprite=0,map=60,x=20,z=20,bag=true,flags={},vars={},settings={1},caught={},seen={},
    party={{species=152,level=10}},box={},boxNames={}}
  Roster.prepare(cart,q)
  for _,row in ipairs(items or {}) do Inventory.add(q,row[1],row[2] or 1) end
  return q
end
local function field(q,dual)
  local game={player=q,cart=cart,dialogue=dialogue,audio=audio,time=5,world={},font=Font.new(cart),dualScreen=dual,
    hud={},screen=noop}
  game.events={mapData=function() return {background=game.signs or {}} end}
  function game:say(text) self.said=text end
  function game:effect(id) return audio:effect(id) end
  return game
end
local function bagOf(q,pocket,id)
  local game=field(q)
  local bag=Bag.new(cart,q,noop)
  bag.game,bag.audio=game,audio
  bag:select(pocket)
  for i,item in ipairs(bag.items) do if item==id then bag.selection=i end end
  return bag,game
end
local function choose(bag,action)
  for i,had in ipairs(bag.actions) do if had==action then bag.choice=i return bag:keypressed("z") end end
  error("no action "..action)
end

-- ------- TRASH
local q=player({{17,150},{18,1},{4,3}})
local bag=bagOf(q,Inventory.pocket(17),17)
bag:keypressed("z")
T.same(bag.actions,{0,1,3,75,8},"USE, TRASH, GIVE, MOVE and CANCEL")
for _,row in ipairs({{"right",2},{"down",4},{"right",5},{"right",3},{"up",1}}) do
  bag:keypressed(row[1])
  T.eq(bag.choice,row[2],"the cursor goes "..row[1])
end
choose(bag,1)
T.check(bag.toss,"asks how many")
bag:draw()
local toss=bag.toss
toss:keypressed("down") T.eq(toss.count,150,"below one it starts at all of them")
toss:keypressed("up") T.eq(toss.count,1,"and the other way round")
toss:keypressed("right") T.eq(toss.count,11,"ten more")
toss:touch(136,100) T.eq(toss.count,111,"a hundred more by touch")
toss:touch(136,100) T.eq(toss.count,150,"but not more than there are")
toss:touch(168,150) T.eq(toss.count,140,"ten less by touch")
bag:keypressed("z")
T.eq(bag.question,dialogue:message(10,55,{dialogue:message(224,17),"140"}),"the Bag asks")
bag:keypressed("z")
T.eq(bag.notice,dialogue:message(10,54,{dialogue:message(224,17),"140"}),"and says so")
bag:keypressed("z")
T.eq(Inventory.count(q,17),10,"thrown away")
bag:select(Inventory.pocket(18))
for i,item in ipairs(bag.items) do if item==18 then bag.selection=i end end
bag:keypressed("z") choose(bag,1)
T.check(bag.question and not bag.toss,"the only one goes without a number")
bag:keypressed("x")
T.eq(Inventory.count(q,18),1,"No keeps it")

-- ------- MOVE
q=player({{17},{18},{19},{20}})
bag=bagOf(q,Inventory.pocket(17),20)
bag:keypressed("z") choose(bag,75)
T.eq(bag.moving,20,"it is in the air")
bag:draw()
bag:keypressed("up")
T.eq(bag.selection,2,"a row up")
bag:keypressed("z")
T.same(bag.items,{17,20,18,19},"let go in another place")
bag:keypressed("z") choose(bag,75)
bag:keypressed("down") bag:keypressed("x")
T.same(bag.items,{17,20,18,19},"B leaves it where it was")
T.eq(bag.selection,2,"and the cursor with it")
Inventory.remove(q,17,1) Inventory.add(q,17,1)
T.same(Inventory.list(q,2),{20,18,19,17},"what is gone comes back at the end")
q=player({{149},{155},{328}})
for pocket=4,5 do
  bag=bagOf(q,pocket,pocket==5 and 155 or 328)
  bag:keypressed("z")
  for _,action in ipairs(bag.actions) do T.check(action~=75,"pocket "..pocket.." stays in order") end
end

-- ------- GB Sounds
local played={}
audio.setGameBoy=function(self,songs) self.gameBoy=songs played[#played+1]=songs or false end
local game=field(player({{502}}))
game.player.registered={502}
Registered.use(game,1)
T.eq(game.said,dialogue:message(10,104),"GB Sounds goes on")
local count=0
for from,to in pairs(audio.gameBoy) do
  count=count+1
  T.check(from>=1000 and to>=1216 and to<1361,"song "..from.." has "..to)
end
T.eq(count,136,"136 songs")
bag=bagOf(game.player,8,502)
bag:keypressed("z")
T.eq(bag.actions[1],128,"the Bag offers STOP")
choose(bag,128)
T.eq(bag.notice,dialogue:message(10,105),"and stops it")
T.check(not audio.gameBoy,"the songs are the usual ones again")

-- ------- what covers the field
q=player({{466},{469},{470},{437}})
q.party[2]={species=492,level=30}
Roster.prepare(cart,q)
q.party[1].form,q.party[2].hp=nil,q.party[2].hp or 1
q.registered={466,469}
game=field(q)
Registered.use(game,1)
T.check(game.fieldPanel and game.menu and game.menu.onTarget,"the Gracidea asks for whom")
game.menu:draw()
game.menu:keypressed("z")
for _=1,200 do if game.menu then game.menu:update(1/30) end end
T.check(game.menu and game.menu.errand,"it has no effect on a Chikorita")
for _=1,20 do if game.menu then game.menu:keypressed("z") game.menu:update(1/30) end end
T.check(not game.menu,"and then the field is back")
Registered.use(game,2)
T.check(game.menu,"the Unown Report opens")
q.registered={470,437}
game=field(q)
Registered.use(game,1)
T.check(game.pc,"the Berry Pots open")
for _,dual in ipairs({false,true}) do
  game=field(q,dual)
  Registered.use(game,2)
  local pad=game.pc
  T.check(pad,"the Pal Pad opens")
  local function run(count,key)
    for i=1,count do
      if game.pc then
        if i==1 and key then game.pc:action(key) end
        game.pc:update(1/60)
        if i==count and game.pc then game.pc:draw() end
      end
    end
  end
  run(20)
  run(30,"z")
  T.eq(pad.panel,"roster","the roster")
  run(20,"right") run(20,"right")
  run(20,"down") run(20,"x")
  T.eq(pad.panel,"menu","and back")
  run(2,"down") run(20,"z")
  T.check(game.namingScreen and not game.pc,"a new friend needs a name")
  game.namingScreen.onAccept()
  run(20)
  T.check(game.pc==pad and pad.panel=="menu" and #pad.people==0,"nobody without one")
  run(2,"down") run(20,"z")
  T.check(pad.message,"the server cannot be reached")
  run(200) run(20,"z")
  T.eq(pad.panel,"code","no code yet")
  run(20,"z")
  run(60,"x")
  T.check(not game.pc,"closed")
end

-- ------- the Dowsing Machine
local function tick(count) for _=1,count do game.time=game.time+1/30 if game.dowsing then game.dowsing:update(1/30) end end end
q=player({{471}})
q.registered={471}
game=field(q,true)
Registered.use(game,1)
local machine=game.dowsing
T.check(machine and not game.menu,"beside the field with two screens")
tick(6)
T.check(not machine.shade,"after a short fade")
machine:draw("CHECK")
at={130,100}
tick(3)
T.eq(machine.signal,0,"only from a touch inside the circle")
T.check(machine:touch(130,100),"a touch in the circle")
tick(60)
T.eq(machine.signal,49,"without an item the signal stays low")
T.eq(machine.needles[1].shown%360,0,"a needle points to the stylus")
game.signs={{kind=2,id=8000,x=23,z=20},{kind=2,id=8001,x=30,z=30},{kind=0,id=1,x=20,z=21}}
at={84,100}
heard={}
tick(60)
T.eq(machine.level,4,"near")
T.eq(machine.signal,159,"the signal rises to the top")
T.eq(machine.needles[1].shown%360,0,"to the right")
T.eq(heard[1][1],2365,"it beeps")
T.check(heard[#heard][2]>heard[1][2],"higher and higher")
T.eq(machine.grid[7*15+10],159,"the tile of the item is the brightest")
machine:draw("CHECK")
q.flags["800"]=true
tick(5)
T.eq(machine.level,3,"one that was taken doesn't count")
at=nil
tick(200)
T.eq(machine.signal,0,"it dies away")
Registered.use(game,1)
T.check(game.menu==machine,"the button again gives it the pad")
down.right=true tick(10) down.right=nil
T.eq(machine.px,104,"which moves the point")
down.a=true tick(10) down.a=nil
T.check(machine.signal>0,"and A searches")
machine:keypressed("x")
T.check(not game.menu and game.dowsing,"B goes on walking")
T.check(machine:touch(210,20),"EXIT")
tick(6)
T.check(not game.dowsing,"puts it away")
Registered.use(game,1) tick(6)
game.battle=true tick(1)
T.check(not game.dowsing,"so does a battle")
game=field(q,false)
Registered.use(game,1)
T.check(game.menu==game.dowsing and game.menu,"with one screen it covers the field")
game.menu:draw(game)
game.menu:keypressed("x")
T.check(not game.menu and not game.dowsing,"until B")
T.finish()
