local T = require("tests.harness").suite("HeartGold field UI")
local World = require("src.core.game4.World")
local Naming = require("src.core.game4.field.Naming")
local PC = require("src.core.game4.field.PC")
local function noop() end
local function resource()
  return {setPixel=noop, setFilter=noop, setWrap=noop, release=noop, send=noop,
    setTexture=function(self,t) self.texture=t end,
    getTexture=function(self) return self.texture end,
    setVertices=function(self,vertices) self.vertices=vertices end}
end
local old = love
love = {
  graphics={newImage=resource, newMesh=resource, newQuad=resource, newShader=resource,
    push=noop, pop=noop, scale=noop, translate=noop, setShader=noop, setDepthMode=noop, setMeshCullMode=noop,
    draw=noop, setColor=noop, getColor=function() return 1,1,1,1 end, rectangle=noop, ellipse=noop},
  image={newImageData=function(w,h,fmt,bytes)
    if bytes then assert(#bytes==w*h*4) end
    return resource()
  end},
}
local Scene = require("src.core.game4.Scene")
local p = {map=135, liftUp=false}
local w = World.new({})
w:setPlayer(p)
local scene = Scene.new({},w)
scene:update(0)
p.liftUp = true
T.check(scene:lifting(),"lift starts on arrival")
scene:update(1/60)
T.eq(scene:height(135,15.25,20),48,"actor height follows moving platform")
scene:update(28/60)
T.check(not scene:lifting() and scene.liftY==496,"lift stops after 29 frames")
p.map=73
scene:update(0)
T.eq(scene.liftY,nil,"lift resets when leaving the gym")
p.map=135
scene:update(0)
T.eq(scene.liftY,496,"resuming on upper floor does not replay lift")

local game = {time=0, effect=noop, player=p, dialogue={message=function(_,bank,index)
  return bank.."."..index
end}}
local result
local function accept(s) result=s end
local name = Naming.new(game,"player",{sprite=97},accept)
name:action("z")
name:action("select")
name:action("right")
name:action("z")
name:pointer(103,67)
name:pointer(35,137)
name:pointer(171,66)
name:action("start")
name:action("z")
T.eq(result,"Ab","case, symbols, touch backspace and Start shortcut")
name=Naming.new(game,"rival",nil,accept)
name:pointer(215,70)
T.eq(result,"254.84","blank rival uses cartridge default")
name=Naming.new(game,"player",nil,accept)
for _=1,7 do name:pointer(226,136) end
name:action("z")
T.eq(result,string.rep("♀",7),"seven multibyte glyphs trigger OK")
name=Naming.new(game,"pokemon",{species=152},accept)
name:action("return")
T.eq(result,nil,"empty nickname preserves species name")

local rom = os.getenv("HEARTGOLD_ROM")
if rom then
  local f = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  game.cart, game.font = cart, require("src.core.game4.Font").new(cart)
  game.dialogue = require("src.core.game4.Dialogue").new(cart)
  game.hud = {message=noop}
  w = World.new(cart)
  w:setPlayer(p)
  scene = Scene.new(cart,w)
  p.towerCleared, p.eggReturned = true,true
  for _,pos in ipairs({{34,548,296},{35,520,275},{73,487,229},{110,15,27},
      {155,6,9},{156,12,10},{135,15,5},{135,15,20}}) do
    local map,x,z = unpack(pos)
    p.map=map
    scene:update(0)
    scene:draw(map,x+0.25,z,{{x=x+0.25,z=z,dir="up",sprite=97,frame=2,jump=5}},1)
  end
  T.check(#scene.areas[28].models[111]>0,"dynamic elevator geometry")
  local Door=require("src.core.game4.field.Door")
  game.world=w
  for _,pos in ipairs({{60,695,396},{67,555,391},{73,495,257},{73,479,257}}) do
    local map,x,z=unpack(pos)
    p.map=map
    local door=assert(Door.load(game,map,x,z))
    door:play(game,true)
    door:seek(door.clip.frames-1)
    scene:draw(map,x,z+1,{},0,nil,door)
    local parts=scene:area(door.cell.area).models[door.id]
    T.check(parts.moving and parts.moving.frame==door.frame and #parts.moving==#parts,
      "animated mesh for door "..door.id)
    local mesh=parts.moving[1].mesh
    T.check(mesh.vertices and mesh~=parts[1].mesh and mesh:getTexture()==parts[1].mesh:getTexture(),
      "only the selected door moves")
    scene:draw(map,x,z+1,{},0)
  end
  for _,map in ipairs({69,144}) do
    p.map=map
    for frame=1,4 do scene:draw(map,14,map==69 and 17 or 10,{},0,frame) end
  end
  for _,id in ipairs({12,14}) do
    local models=scene.areas[26].models
    T.check(models[id] and models[id.."/2"] and models[id.."/3"] and models[id.."/4"],
      "escalator texture cycle "..id)
  end
  p.map=135
  local actor={x=15,z=5,dir="down",sprite=97}
  for id=1,14 do
    actor.emote=id
    scene:draw(135,15,5,{actor},id)
    scene:draw(135,15,5,{actor},id+0.3)
  end
  T.eq(#scene.bubbles,14,"all field emote texture sequences")
  local leader=w:object(135,0)
  leader.emote=9
  for i=0,3 do
    scene:draw(135,15,5,{{x=15,z=5,sprite=97,dir="up",emote=1},
      {x=15,z=6,sprite=97,dir="up",emote=7}},20+i/10)
  end
  T.check(scene.emotes[leader].start==20 and scene.emotes[1].start==20 and scene.emotes[2].start==20,
    "map, player and partner emotes retain independent start times")
  leader.emote=nil
  scene:draw(135,15,5,{{x=15,z=5,sprite=97,dir="up"}},21)
  T.check(not next(scene.emotes),"emotes end on disappearance")
  for _,kind in ipairs({"rival","player","pokemon"}) do
    local screen=Naming.new(game,kind,{species=155,sprite=97},accept)
    for i=1,3 do
      screen:draw()
      screen:action("select")
      game.time=game.time+1
    end
    T.check(screen.boards[3],"symbol page for "..kind)
  end

  local lead = {species=152,level=5,isStarter=true}
  local other = {species=16,level=3,hp=1,status="poison",item=17,nickname="Test",juice={1,0,0,0,0}}
  p.starter,p.party,p.box = 152,{lead,other},{}
  local Boxes=require("tests.gen4.support.boxes")
  local pc
  local function input(...) Boxes.press(pc,...) end
  local function tap(x,y)
    pc:pointer(x,y)
    input()
  end
  local bare=love
  love=require("tests.gen4.support.screens").love()
  pc=PC.new(game,noop,0)
  other.hp=0
  input("z","z")
  T.check(pc.words.low==game.dialogue:message(25,6) and p.party[1]==lead,"keep at least one battle-ready member")
  other.hp=1
  input("x","x","right","z","z","z")
  T.check(#p.party==1 and p.box[1]==other,"deposit preserves original record")
  T.check(other.hp==other.maxHp and other.status==nil,"storage restores health")
  T.check(other.juice==nil,"and ends what an Aprijuice did")
  -- Onto the tray with the hand, to the second Box and into it.
  pc=PC.new(game,noop,2)
  input()
  pc:draw()
  input("z","z","up","right","z")
  T.eq(other.pcSlot,31,"move across boxes")
  T.eq(#p.box,1,"storage save stays dense")
  T.check(not p.activeBox or p.activeBox==1,"the open one stays open")
  -- By the arrow to the next one, and an item for the party.
  input("x")
  tap(156,28)
  T.eq(p.activeBox,2,"the next one")
  pc=PC.new(game,noop,3)
  T.eq(pc.store.active,1,"active box restored")
  input()
  tap(130,180)
  input("z","right","right","right","right","right","right","z")
  T.check(lead.item==17 and other.item==nil,"transfer held item without moving record")
  pc=PC.new(game,noop,1)
  input("z","down","z")
  pc:draw()
  T.check(pc.detail and pc.detail.boxed and pc.detail.count==30,"boxed summary")
  T.eq(pc.detail.record,other,"of the one under the hand")
  input("up","x")
  T.check(not pc.detail and pc.selected==0 and pc.at==35,"back to the Box")
  input("up","z")
  T.check(#p.box==0 and p.party[2]==other and not other.pcSlot,"withdraw into party")
  T.check(p.hp==lead.hp and p.pp==lead.pp,"starter fields remain synchronized")
  input("up")
  for _=1,18 do input("right");pc:draw() end
  T.eq(pc.store.active,1,"all the way around")
  pc=PC.new(game,noop,0)
  input("z","z","z")
  T.check(p.party[1]==other and p.box[1]==lead,"deposit starter with a healthy reserve")
  love=bare
end
love=old
T.finish()
