-- Pictures from Route 42 to the Lake of Rage: the hiker's bump, the antenna in
-- Mahogany Town with and without the tree, the toll, the lake with much and
-- little water, and Lance flying away. Needs the region open. Use a fresh,
-- imported test identity.
--   HG_LAKE_OUT=/out hg-driver tests/drivers/heartgold_lake.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_LAKE_OUT"),"set HG_LAKE_OUT")
  local Profile=require("src.core.game4.Profile")
  local Identity=require("src.core.game4.Identity")
  local ROUTE42,TOWN,LAKE,GATE=44,87,88,245
  assert(game.world.names[LAKE],"The Lake of Rage is not open")
  game.strict,game.title=true,nil
  game.world.random=function(a,b) return b or a end -- no wild battles
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local date,weekday=os.date,3
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.wday,now.hour=weekday,12 end
    return now
  end
  local function place(map,x,z,dir,change)
    local p=Profile.new(0,"Ethan")
    p.fieldVersion,p.money,p.flags,p.vars=2,3000,{},{}
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,40,true,true,true,true
    local mon=Identity.new(game.cart,157)
    mon.species,mon.level,mon.isStarter,mon.moves=157,40,true,{52}
    p.party={mon}
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    p.trainers=setmetatable({},{__index=function() return true end})
    for _,id in ipairs({483,484,504,506,508,510,649,651,652,650,716,669,675}) do p.flags[tostring(id)]=true end
    p.flags["670"]=true
    p.map,p.x,p.z,p.dir=map,x,z,dir
    game.player,game.adopted=p,nil
    if change then change(p) end
    -- The scene before may have been left in the middle.
    if game.events then game.events.thread,game.events.tracks,game.events.timer,game.events.task=nil,nil,nil,nil end
    game.dialog,game.pages,game.after,game.prompt,game.motion=nil,nil,nil,nil,nil
    game:place()
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    return p
  end
  local function shot(name)
    game:draw()
    local image=game.canvas:newImageData()
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    return image:getString()
  end
  local function step(n) for _=1,n do game:step(1/60) end end
  -- Goes on until found() answers, pressing A at every message.
  local function untilTrue(found,what)
    for _=1,6000 do
      if found() then return end
      if game.dialog then game.textTime=1e7;game:advance("z") end
      step(1)
    end
    error("Never saw "..what)
  end

  local p=place(ROUTE42,432,174,"right")
  game:walk("right");step(20)
  game:walk("right")
  untilTrue(function() return (p.jump or 0)>=8 end,"the leap back")
  shot("bump-up")
  untilTrue(function() return not p.jump end,"the landing")
  shot("bump-down")
  untilTrue(function() return not game.events.thread and not game.motion end,"the end of the scene")
  assert(p.x==432 and game.follower.x==431,"both were bumped back")

  place(TOWN,527,172,"up");step(4)
  local stands=shot("antenna-tree")
  place(TOWN,527,172,"up",function(q) q.vars["16438"]=25096 end);step(4)
  assert(shot("antenna-gone")~=stands,"the tree is still there")
  place(GATE,5,11,"up")
  untilTrue(function() return game.dialog end,"the toll")
  shot("toll")

  local cleared=function(q) q.flags["202"],q.flags["201"]=true,true end
  for _,day in ipairs({3,4}) do
    weekday=day
    local kind=day==3 and "high" or "low"
    for name,where in pairs({shore={528,82,"up"},middle={526,79,"up"},west={496,79,"up"},north={497,44,"up"}}) do
      place(LAKE,where[1],where[2],where[3],cleared);step(40)
      shot("lake-"..name.."-"..kind)
    end
  end
  weekday=3
  place(LAKE,525,73,"up",function(q) q.flags["483"],q.travel=false,"surf" end);step(30)
  shot("gyarados")

  local sides={south={528,84,"up"},west={527,83,"right"}}
  for side,where in pairs(sides) do
    p=place(LAKE,where[1],where[2],where[3],function(q) q.flags["484"]=false end)
    step(10)
    shot("lance-"..side.."-0")
    game:talk()
    local lance,dragonite=game.world:object(LAKE,8),game.world:object(LAKE,10)
    untilTrue(function() return dragonite.unseen end,"the flash")
    step(8);shot("lance-"..side.."-1")
    untilTrue(function() local s=game.motion and game.motion.pictures[1];return s and s.flyer and s.flyer.shown end,"Dragonite")
    step(6);shot("lance-"..side.."-2")
    step(10);shot("lance-"..side.."-3")
    untilTrue(function() return lance.unseen end,"Lance picked up")
    shot("lance-"..side.."-4")
    step(12);shot("lance-"..side.."-5")
    untilTrue(function() return not game.events.thread and not game.motion end,"the end of the flight")
    step(4);shot("lance-"..side.."-6")
    assert(p.vars[tostring(0x40A8)]==1,"on to the shop")
  end
  os.date=date
  print("HeartGold Lake of Rage: pictures")
end
