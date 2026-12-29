-- Pictures of the Dragon's Den: the way in, the whirlpool from every side, the
-- Shrine with its questions and the Rising Badge, Clair at the way out, and the
-- four who meet at the lake later. Needs the region open. Use a fresh, imported
-- test identity.
--   HG_DEN_OUT=/out hg-driver tests/drivers/heartgold_den.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_DEN_OUT"),"set HG_DEN_OUT")
  local Profile=require("src.core.game4.Profile")
  local ENTRANCE,DEN,SHRINE,ROUTE41=125,253,288,95
  assert(game.world.names[DEN],"The Dragon's Den is not open")
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  -- Pictures take longer than sounds do, so nothing waits for one.
  function game.audio.effectPlaying() return false end
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local said
  function game.onMessage(_,bank,id) said=bank.."/"..id end
  local function tick(n) for _=1,n or 1 do game:update(1/60) end end
  local function tap(key)
    game:keypressed(key);game:keyreleased(key);tick()
  end
  local function shot(name)
    game:draw()
    local image=game.canvas:newImageData()
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    image:release()
  end
  local function place(map,x,z,dir,change)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,50,true,true,true,true
    p.party,p.box={{species=157,level=50,hp=150,maxHp=150,friendship=70,moves={33,43},isStarter=true},
      {species=160,level=50,hp=150,maxHp=150,friendship=70,moves={57,250}}},{}
    p.repel=250
    Profile.prepare(p)
    for i=0,6 do Profile.giveBadge(p,i) end
    for id,on in pairs({[0xEA]=false,[521]=true,[527]=true,[736]=true}) do p.flags[tostring(id)]=on end
    if change then change(p) end
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player=p
    if game.events then game.events.thread=nil end
    game.dialog,game.list,game.pages=nil,nil,{}
    game.fade,game.motion,game.follower,said=nil,nil,nil,nil
    game:place(true)
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    if game.world.effect then error("The foam stayed behind") end
    return p
  end
  -- Reads on until a message is there in full, answering with the first choice.
  local function until_(message,answer)
    for _=1,12000 do
      if game.list and not (said==message) then tap(answer and answer(game.list) or "z")
      elseif game.dialog and not game:isPrinting() then
        if said==message then return end
        tap("z")
      else tick() end
    end
    error("Never came to "..message.." after "..tostring(said))
  end

  place(ENTRANCE,6,9,"up");tick(20);shot("entrance")
  place(DEN,28,7,"down");tick(20);shot("den")
  place(DEN,28,50,"down");tick(20);shot("island")

  -- Through the pool from the south and the north, and one on Route 41 from
  -- the other two sides.
  for _,way in ipairs({{DEN,14,39,"up"},{DEN,14,35,"down"},{ROUTE41,nil,nil,"left"},{ROUTE41,nil,nil,"right"}}) do
    local map,x,z,dir=unpack(way)
    if not x then
      local w=game.world
      w:renderCell(map,0,0)
      local d=dir=="left" and -1 or 1
      for cx=0,w.matrices[1] and w.matrices[1].width*32 or 1024 do
        for cz=0,1024 do
          local cell=not x and w:cell(map,cx,cz)
          if cell and cell.map==map and (w:tile(map,cx+d,cz) or 0)%256==17 and (w:tile(map,cx,cz) or 17)%256~=17
              and (w:tile(map,cx+d,cz-1) or 0)%256==17 and (w:tile(map,cx+d,cz+1) or 0)%256==17
              and w:canStand(map,cx,cz,nil,{travel="surf"}) then x,z=cx,cz end
        end
      end
      assert(x,"No pool on Route 41")
    end
    local p=place(map,x,z,dir,function(p) p.travel="surf" end)
    tick(20);shot("pool-"..dir)
    tap("z");until_("211/29");shot("ask-"..dir)
    tap("z");until_("211/30");tap("z")
    local n=0
    for _=1,2000 do
      if not game.world.effect and n>0 then break end
      tick()
      if game.world.effect then
        n=n+1
        if n==2 or n%64==32 then shot(("cross-%s-%03d"):format(dir,n)) end
      elseif n==0 and game.motion and _==40 then shot("banner-"..dir) end
    end
    assert(n>200 and p.travel=="surf","The crossing")
    tick(10);shot("over-"..dir)
  end

  -- The first question, a refused answer, and the Badge.
  place(SHRINE,6,18,"up")
  until_("130/0");shot("master")
  local asked
  until_("130/7",function(list)
    if not asked then assert(list.question,"The question stays");tick(20);shot("question");asked=true end
    return list.items[list.cursor].value==1 and "z" or "down"
  end)
  shot("refused")
  until_("130/10",function(list) return list.items[list.cursor].value==1 and "down" or "z" end)
  shot("clair")
  until_("130/19");shot("badge")
  until_("130/20");shot("praise")

  place(DEN,28,15,"up",function(p)
    p.vars["16579"],p.vars["16580"]=1,1
    p.flags["521"],p.flags["234"]=false,true
  end)
  tick(20);shot("way-out")
  tap("up");until_("129/5");shot("tm59")

  -- The rival, Lance and Clair, when the player comes back from Mt. Moon.
  place(DEN,24,42,"down",function(p)
    p.vars["16579"],p.vars["16580"],p.vars["16636"]=1,2,1
    p.flags["736"]=false
  end)
  -- Upstairs, not on the lake below.
  game.player.y,game.player.rivalName=32,"Silver"
  tick(20);shot("rival")
  tap("down");until_("129/15");shot("lance");until_("129/19");shot("four")
  for _=1,4000 do
    if game.battle and game.battle.phase=="choose" then break end
    if game.dialog and not game:isPrinting() then tap("z") else tick() end
  end
  assert(game.battle and game.battle.phase=="choose","The battle beside the rival")
  shot("battle")
  print("HeartGold Dragon's Den: pictures of the lake, the Shrine and the battle")
end
