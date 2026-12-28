-- Pictures of Celadon City, its Gym, store and flats, Cycling Road and the
-- certificates, with one screen and with two. The region must be open in
-- maps/celadon.lua. Use a fresh, imported test identity.
--   HG_OUT=/out hg-driver tests/drivers/heartgold_celadon.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  assert(require("src.core.game4.Maps")[55],"Celadon City isn't open yet")
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Certificate=require("src.core.game4.Certificate")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.map,p.x,p.z,p.dir=55,1231,240,"down"
  p.starter,p.spawn,p.money=155,6,60000
  p.party={{species=157,level=60,moves={15},pp={}},{species=95,level=50,moves={33},pp={}}}
  p.badges,p.badgeSet=1,{["1"]=true}
  p.inventory={["450"]=1}
  p.vars,p.trainers=p.vars or {},p.trainers or {}
  p.vars[tostring(0x412C)]=1
  for id=300,600 do p.trainers[tostring(id)]=true end
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  game.world:setPlayer(p)
  game:place()
  game.audio.fanfarePlaying=function() return false end -- the clock here runs ahead of the sound
  local n=0
  local function save(canvas,name)
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,n,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name)
    game.areaTimer=0
    game:draw()
    n=n+1
    save(game.canvas,name)
    if game.dualScreen then save(game.bottom,name.."-lower") end
  end
  local function play(found,seconds)
    for _=1,(seconds or 60)*30 do
      if found and found() then return true end
      if game.dialog and not game:isPrinting() then game:action("z") end
      game:update(1/30)
      if not found and not game.events.thread and not game.motion and not game.dialog
        and not game.fade and not game.shade then return true end
    end
    error(("The scene did not end: map %d %d,%d"):format(p.map,p.x,p.z))
  end
  local function go(map,x,z,dir,travel)
    p.map,p.x,p.z,p.dir,p.y,p.travel=map,x,z,dir,nil,travel
    game:place()
    if travel then for _=1,3 do game:update(1/30) end else play() end
  end
  local function speak() return game.dialog and not game:isPrinting() end
  for _,at in ipairs({{55,1231,240,"down","center"},{55,1202,240,"up","store"},{55,1219,240,"up","flats"},
      {55,1209,254,"right","corner"},{55,1201,268,"up","gym"},{55,1200,226,"left","ball"},
      {395,7,44,"up","gym-door"},{395,2,33,"up","gym-twins"},{395,7,21,"up","gym-middle"},{395,1,17,"up","gym-left"},
      {395,7,5,"up","erika"},{422,1161,276,"left","route16-east"},{415,8,4,"down","house"},{421,7,7,"left","gate"},
      {370,12,10,"up","store1"},{371,16,5,"up","store2"},{372,12,6,"up","store3"},{373,14,6,"up","store4"},
      {374,12,8,"up","store5"},{375,14,6,"up","store6"},{376,8,8,"up","flats1"},{377,7,6,"up","flats2"},
      {378,8,9,"up","gamefreak"},{379,3,8,"up","roof-left"},{379,10,9,"up","roof"},{380,6,9,"up","roof-room"},
      {383,7,10,"up","restaurant"},{393,8,15,"up","pokecenter"},{443,3,5,"down","lift"}}) do
    if at[1]==443 then p.dynamicWarp={map=376,warp=2,x=3,z=2,dir="down"};p.vars[tostring(0x4125)]=1 end
    go(at[1],at[2],at[3],at[4])
    shot(at[5])
  end
  go(24,1146,277,"left","bike");shot("route16")
  go(25,1131,304,"down","bike")
  for _=1,24 do game:update(1/30) end
  shot("slope")
  assert(p.z>312 and p.dir=="down","nobody rolled")
  go(25,1135,408,"down","bike")
  for _=1,4 do game:update(1/30) end
  shot("slope-end")
  go(26,1150,426,"right","bike");shot("route18")
  go(423,3,7,"right","bike");shot("gate18")
  -- The friend's visit to Game Freak.
  p.vars[tostring(0x412C)]=0
  p.map,p.x,p.z,p.dir,p.y,p.travel=378,3,3,"down",nil,nil
  game:place()
  play(speak);shot("friend")
  game:action("z");play(function() return game.events.thread and speak() end);shot("friend-closer")
  play();shot("friend-gone")
  -- The certificates.
  for _,two in ipairs({false,true}) do
    if two then game.options.dualScreen=true;game:applyOptions() end
    for id=0,2 do
      local tag=(two and "two-" or "").."certificate"..id
      p.party[1].species=({[0]=157,155,two and 157 or 95})[id]
      local done
      game.menu=Certificate.new(game,id,function() game.menu,game.fieldPanel=nil,nil;done=true end)
      game.fieldPanel=true
      local menu=game.menu
      local function to(state,ticks)
        for _=1,300 do
          if menu.state==state and menu.tick>=ticks then return end
          game:update(1/30)
        end
        error("no "..state)
      end
      if id==0 then to("in",3);shot(tag.."-fade") end
      to("shown",10);shot(tag)
      if two then to("slide",24);shot(tag.."-half");to("wait",1);shot(tag.."-below") end
      to("wait",1);menu:keypressed("z")
      for _=1,20 do game:update(1/30) end
      assert(done,"it stays")
    end
  end
  print("Celadon City: "..n.." pictures")
end
