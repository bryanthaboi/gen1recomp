-- Pictures of the film of a trade, with two screens and with one. Use a fresh,
-- imported test identity.
--   HG_OUT=/out/trade hg-driver tests/drivers/heartgold_trade.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Film,Loan=require("src.core.game4.field.TradeFilm"),require("src.core.game4.field.Loan")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.map,p.x,p.z,p.dir=191,12,9,"up"
  p.starter,p.spawn,p.money=155,7,60000
  local function party()
    p.party={{species=51,level=40,moves={33},pp={["33"]=35}}}
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
  end
  party()
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world:setPlayer(p)
  game:place()
  -- The clock here runs ahead of the sound.
  game.audio.fanfarePlaying=function() return false end
  local function save(canvas,name)
    local f=assert(io.open(("%s/%s.png"):format(out,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  for _,two in ipairs({true,false}) do
    game.options.dualScreen=two
    game:applyOptions()
    party()
    Film.start(game,1,Loan.record(game.cart,game.dialogue,tonumber(os.getenv("HG_TRADE") or 6),40))
    local film=game.pc
    film.period=tonumber(os.getenv("HG_PERIOD") or film.period)
    local shots={}
    for at in (os.getenv("HG_TICKS") or "4 60 110 185 200 222 250 274 300 330 362 384 460 520 577 596 612 640 678 712 722 735 765 775 800 830 855 890 910 950 975 1025 1036 1052 1075 1108 1118 1123 1135 1200 1260"):gmatch("%d+") do
      shots[tonumber(at)]=true
    end
    while game.pc do
      film:update(1/30)
      if shots[film.tick] then
        game:draw()
        local name=("%s-%04d"):format(two and "two" or "one",film.tick)
        save(game.canvas,name)
        if two then save(game.bottom,name.."-lower") end
      end
    end
    game:update(1/30)
    game:draw()
    assert(p.party[1].species~=51 and not game.pc)
  end
  print("HeartGold trade film: pictures taken")
  love.event.quit(0)
end
