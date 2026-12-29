-- Surf with held buttons, from teaching HM03 to Continue on the water. The
-- timing and the tune are those of player_avatar_actions.c.
local T=require("tests.harness").suite("HeartGold Surf")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Game=require("src.core.Game4")
local Actors=require("src.core.game4.Actors")
local Bag=require("src.core.game4.Bag")
local Menu=require("src.core.game4.FieldMenu")
local Profile=require("src.core.game4.Profile")
local SaveCheck=require("src.core.game4.SaveCheck")
local Encoder=require("src.core.SaveSerializer")
local World=require("src.core.game4.World")
local Travel=require("src.core.game4.field.Travel")
local function noop() end

local function player(map,x,z,dir,sprite)
  local p=Profile.new(sprite or 0,"Ethan")
  p.party={{species=155,level=20,moves={33,43},isStarter=true},{species=158,level=20,moves={10,43}}}
  p.box,p.starter={},155
  p.map,p.x,p.z,p.dir=map,x,z,dir
  p.inventory={["422"]=1,["450"]=1}
  p.repel=250
  return p
end
local function open(p)
  local game=Game.new()
  game.input:init(true)
  game.log,game.cries,game.said={},{},{}
  game.audio={update=noop,ambient=noop,stopEffect=noop,
    cry=function(_,id) game.cries[#game.cries+1]=id end,
    play=function(self,map) self.song=type(map)=="number" and map<1000 and self.override or map end,
    effect=function(_,id) game.log[#game.log+1]=id end}
  game.scene={lifting=noop,update=noop,height=function() return 0 end,world={player=p}}
  game.cart,game.world,game.strict=cart,World.new(cart,function() return 100 end),true
  game.world:setPlayer(p)
  game.dialogue=require("src.core.game4.Dialogue").new(cart)
  game.font=require("src.core.game4.Font").new(cart)
  game.hud=require("src.core.game4.Hud").new(cart,game.font)
  function game.onMessage(_,bank,id) game.said[#game.said+1]=bank.."/"..id end
  game.player=p
  Profile.prepare(p)
  game:place()
  for _=1,30 do game:update(1/60) end
  assert(not game.events.thread and not game.dialog,"the map opened with a scene")
  return game
end
local function tick(game,n) for _=1,n or 1 do game:update(1/60) end end
local held
local function hold(game,key)
  if held then game.input:keyreleased(held) end
  held=key
  if key then game.input:keypressed(key) end
end
local function press(game,key)
  game.input:keypressed(key);tick(game);game.input:keyreleased(key);tick(game)
end
local function heard(game,id)
  for _,v in ipairs(game.log) do if v==id then return true end end
  return false
end
-- The display frames each tile takes until n tiles are done or all is still.
local function tiles(game,n)
  local p,list,last=game.player,{},0
  local x,z=p.x,p.z
  for i=1,200 do
    tick(game)
    if p.x~=x or p.z~=z then
      x,z=p.x,p.z
      list[#list+1],last=i-last,i
      if #list==n then break end
    elseif not n and not game.motion and i>last+3 then break end
  end
  return table.concat(list," ")
end
-- One tile, letting go as soon as it has begun.
local function step(game,dir)
  hold(game,dir)
  for _=1,30 do if game.motion then break end;tick(game) end
  hold(game)
  return tiles(game)
end
local function openBag(game,id)
  local panel=require("tests.gen4.support.bag"){player=game.player,game=game,items={id},selection=1,pocket=4,cart=cart,
    messages=game.dialogue,audio=game.audio}
  local menu=setmetatable({panel=panel},Menu)
  panel.onClose=function() menu.panel=nil end
  game.menu=menu
  return panel
end
-- Uses HM03 on the party member at that place. Returns what the Bag says.
local function teach(game,at)
  local panel=openBag(game,422)
  Bag.keypressed(panel,"z");Bag.keypressed(panel,"z") -- HM03, USE
  for _=1,4 do if panel.party then break end;Bag.keypressed(panel,"z") end
  panel.party.cursor=at
  Bag.keypressed(panel,"z")
  local errand=panel.party.errand
  local message,all=nil,{}
  for _=1,600 do
    if not panel.party then break end
    panel:update(1/60)
    if errand.message and errand.message~=message then
      message=errand.message
      all[#all+1]=message.text:gsub("\n"," ")
    end
    if message and message.shown>=#message.text then Bag.keypressed(panel,"z") end
  end
  local notice=table.concat(all," ")
  game.menu=nil
  return notice or ""
end
-- Talks to the water, answers and waits for the end.
local function board(game,answer)
  game.said={}
  press(game,"z")
  for _=1,900 do
    if game.dialog then
      game.textTime=1e7
      if game.prompt and not game.pages[1] then game:advance(answer or "z") else game:advance("z") end
    end
    tick(game)
    if not game.events.thread and not game.dialog then break end
  end
  return table.concat(game.said," ")
end
local function continue(game,label)
  local p=game.player
  p.actors=game.world:snapshot(p.map)
  local fine,why=SaveCheck.check(cart,p,game.world)
  T.check(fine,label..": can be saved, "..tostring(why or ""))
  local saved=Encoder.decode(Encoder.encode(p))
  p.actors=nil
  T.eq(Profile.refusal(game.world,saved),nil,label..": Continue accepts it")
  return open(saved)
end

-- HM03 goes to a Pokémon that can learn it, and is not used up.
local p=player(78,395,156,"right")
local game=open(p)
T.check(teach(game,1):find("not compatible",1,true),"the Bag says so")
T.eq(#p.party[1].moves,2,"Cyndaquil can't learn Surf")
T.check(teach(game,2):find("learned Surf",1,true),"the Bag teaches it")
T.eq(p.party[2].moves[3],57,"Totodile learns Surf")
T.eq(p.inventory["422"],1,"HM03 stays in the Bag")

-- Without the Fog Badge the water has nothing to say, whatever else is there.
T.check(not Travel.boards(game.world,p) and board(game)=="" and p.travel==nil,"no Surf without the Fog Badge")
for i=0,15 do if i~=3 then p.badgeSet[tostring(i)]=true end end
T.eq(board(game),"","the other Badges don't help")
hold(game,"right");tick(game,30);hold(game)
T.check(p.x==395 and p.travel==nil,"and nobody walks into the water")
p.badgeSet,p.badges={["3"]=true},1
p.party[2].moves[3]=nil
T.eq(board(game),"","nor without a Pokémon that knows Surf")
p.party[2].moves[3],p.party[2].egg=57,true
T.eq(board(game),"","an Egg doesn't count")
p.party[2].egg=nil

-- Saying no, then yes.
T.eq(board(game,"x"),"211/14","the water asks")
T.check(p.travel==nil and p.x==395,"No stays on land")
game.log,game.cries={},{}
step(game,"up");step(game,"down")
T.check(p.x==395 and p.z==156 and game.follower~=nil,"back at the shore with the partner")
p.dir="right"
T.eq(board(game),"211/14 211/15","Yes uses Surf")
T.eq(p.travel,"surf","the player surfs")
T.check(p.x==396 and p.z==156,"one tile out")
T.eq(p.y,game.world:height(78,396,156,p.y),"at the height of the water")
T.eq(game.cries[1],158,"the one that knows Surf cries")
T.eq(game.audio.song,1014,"with the Surf song")
T.check(heard(game,1546) and heard(game,1606),"the jump is heard")
T.eq(Travel.state(p),2,"scripts see the surfing state")
T.check(game.follower==nil and #game:cast()==1,"the partner is in its Ball")
T.eq(game.world.mount,nil,"nothing is left on the shore")
local hero=game:cast()[1]
T.check(hero.sprite==178 and hero.surf==true,"Ethan sits on a Pokémon")

-- Moving: four field updates a tile.
game.log={}
hold(game,"right")
T.eq(tiles(game,3),"9 8 8","four field updates a tile")
hold(game);tiles(game)
T.check(not game.follower and p.travel=="surf","still surfing")
local _=openBag(game,450)
Bag.keypressed(_,"z");Bag.keypressed(_,"z")
T.check(game.dialogue:message(40,37,p.name):find(_.notice,1,true)==1,"no Bicycle on the water")
game.menu=nil
T.eq(board(game),"","the water asks nothing now")

-- Continue on the water.
local again=continue(game,"on the water")
T.check(again.player.travel=="surf" and again:cast()[1].sprite==178,"Continue finds Ethan on the water")
T.eq(again.audio.song,1014,"with the Surf song")
T.eq(again.follower,nil,"and no partner")
step(again,"left")
T.eq(again.player.x,p.x-1,"and it can move on")
local bad=Encoder.decode(Encoder.encode(p))
bad.travel=nil
T.eq(Profile.refusal(game.world,bad),"place","nobody stands in the water on foot")
bad.travel="bike"
T.eq(Profile.refusal(game.world,bad),"place","or on the Bicycle")

-- Back to land: one jump of eight updates, and the Pokémon stays behind.
p=again.player
game=again
while p.x>396 do step(game,"left") end
while p.z>156 do step(game,"up") end
T.check(p.x==396 and p.z==156 and p.travel=="surf","next to the shore")
game.log={}
hold(game,"left");tick(game,6)
hero=game:cast()[1]
local mount=game.world.mount
T.check(mount and mount.x==396 and mount.z==156,"the Pokémon waits on its tile")
T.check(hero.sprite==Actors.male and not hero.surf and hero.jump>0,"Ethan jumps off")
hold(game)
T.eq(tiles(game),"11","in eight field updates")
T.check(p.x==395 and p.z==156 and p.travel==nil and not game.world.mount,"and stands on land")
T.check(heard(game,"jump") and heard(game,1606),"the jump is heard")
T.eq(game.audio.song,78,"Ecruteak City's own song is back")
T.eq(game.follower,nil,"the partner waits for the first step")
step(game,"left")
T.check(game.follower~=nil and game:cast()[2]~=nil,"and comes out")
hold(game,"left")
T.eq(tiles(game,3),"17 16 16","walking is as before")
hold(game);tiles(game)
again=continue(game,"on land again")
T.check(again.player.travel==nil and not Encoder.encode(again.player):find("travel"),"nothing about Surf in that save")

-- A Water type in front hops twice and does it alone. Lyra, from the Bicycle.
local function surfer(...)
  local p=player(...)
  p.party={p.party[2],p.party[1]}
  p.party[1].moves={57}
  p.starter,p.badgeSet=158,{["3"]=true}
  return p
end
p=surfer(78,396,156,"left",Actors.female)
p.travel="surf"
game=open(p)
step(game,"left");step(game,"left");step(game,"right")
p.dir="right"
T.check(p.x==395 and game.follower~=nil,"on foot with the partner")
local mood=p.party[1].mood
game.log={}
board(game)
local hops=0
for _,id in ipairs(game.log) do if id==1546 then hops=hops+1 end end
T.eq(hops,4,"two hops of the partner, its leap onto the water and the player's own")
T.eq(p.party[1].mood,mood+1,"it is glad to help")
T.check(p.travel=="surf" and game:cast()[1].sprite==179,"Lyra surfs")
step(game,"left")
T.eq(p.travel,nil,"and gets off")
Travel.set(game,"bike")
p.dir="right"
T.eq(board(game),"211/14 211/15","the water asks a cyclist too")
T.check(p.travel=="surf" and p.song==nil and game.bike==nil,"the Bicycle is put away")
T.eq(game.audio.song,1014,"for the Surf song")

-- Water goes on over the edge of a map, warps end on foot.
p=surfer(34,566,382,"down")
p.travel="surf"
game=open(p)
hold(game,"down");tiles(game,3);hold(game);tiles(game)
T.check(p.map==67 and p.travel=="surf" and game.audio.song==1014,"from Route 30 into Cherrygrove City")
game:place()
T.check(p.travel==nil and game.audio.song==67,"any warp ends on foot")

-- The pictures: one for each direction, from the cartridge.
local actors=Actors.new(cart)
for _,sprite in ipairs({178,179}) do
  local seen,n={},0
  for _,dir in ipairs({"up","down","left","right"}) do
    local pose=actors:frame(sprite,dir,0)
    T.check(pose.width==32 and pose.height==32,"32x32")
    if not seen[pose.rgba] then seen[pose.rgba]=true;n=n+1 end
  end
  T.eq(n,4,"four pictures of "..sprite)
end
T.finish()
