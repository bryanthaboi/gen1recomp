-- Pictures of the ways into a battle: the waves of the water by day and by
-- night, the moving camera of Latias, and those of Ho-Oh and Lugia at the
-- places they are fought. Use a fresh, imported test identity.
--   HG_OUT=/out/wipes hg-driver tests/drivers/heartgold_wipes.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do Maps[id]=row end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.starter,p.spawn,p.rivalName=155,7,"Silver"
  p.party={{species=155,level=50,moves={33},pp={["33"]=35}}}
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  p.map,p.x,p.z,p.dir=9,1035,302,"down"
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  game.world:setPlayer(p)
  local date,hour=os.date,12
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour=hour end
    return now
  end
  local function save(canvas,name)
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function play(name,species,map,x,z,ticks,how)
    how=how or {}
    p.map,p.x,p.z,p.dir,p.y,p.travel=map,x,z,how.dir or "down",how.y,how.travel
    hour=how.hour or 12
    game.dualScreen=how.dual
    game:place()
    game.areaTimer=0
    for _=1,60 do
      if game.dialog and not game:isPrinting() then game:action("z") end
      game:update(1/30)
    end
    game.dialog=nil
    game:draw()
    game:startBattle(species,45,function() end)
    local wipe=assert(game.battle.transition)
    local tick=0
    for _,at in ipairs(ticks) do
      while tick<at do game:update(1/30); tick=tick+1; game:draw() end
      save(game.canvas,("%s-%03d"):format(name,at))
      if how.dual then save(game.bottom,("%s-%03d-lower"):format(name,at)) end
    end
    while tick<200 and game.battle.transition do game:update(1/30); tick=tick+1; game:draw() end
    assert(not game.battle.transition,name.." has no end")
    print(name,wipe.kind,tick)
    game.battle=nil
  end
  play("waves",72,95,244,352,{6,28,32,36,38,40,44,48,52,55},{travel="surf",dir="right"})
  play("waves-night",72,95,244,352,{8,40,57},{travel="surf",dir="right",hour=22,dual=true})
  play("latias",380,9,1035,302,{8,15,16,21,24,26,31,36,40,44,48,52,56,60,63,66,68,70,72,74,78,85},{dir="up",dual=true})
  play("hooh",250,340,15,17,{15,17,25,40,57,63,66,68,70,72,80,100,120,136},{dir="up"})
  play("lugia",249,244,16,20,{15,17,25,40,57,63,66,68,70,72,80,100,120},{dir="up"})
  love.event.quit()
end
