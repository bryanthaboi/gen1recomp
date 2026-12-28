-- Pictures of Lamp Jump, Ring Drop and Snow Throw, played by
-- tests/gen4/support/pokeathlon_throw.lua. Use a fresh, imported test identity.
--   HG_OUT=/out/th HG_EVERY=130 hg-driver tests/drivers/heartgold_throw_events.lua
-- Puts every HG_EVERYth frame of each event on a sheet: eight as one screen
-- shows them, then eight as two do. HG_SHOW picks one event by its name. In
-- the second half of each event the hand of the pad is on the screen too.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local every,show=tonumber(os.getenv("HG_EVERY") or 170),os.getenv("HG_SHOW")
  -- Files that the cache doesn't have yet come from the cartridge itself.
  local whole
  local read=game.cart.read
  function game.cart.read(path)
    local ok,bytes=pcall(read,path)
    if ok and bytes then return bytes end
    if not whole then
      local f=assert(io.open(os.getenv("HEARTGOLD_ROM"),"rb"))
      whole=require("src.import.gen4.Cart").open(f:read("*a"));f:close()
    end
    return whole.read(path)
  end
  local Support=require("tests.gen4.support.pokeathlon")
  local stub=Support.game(game.cart,tonumber(os.getenv("HG_SEED") or 1))
  -- Real sound would hold up a run that is faster than the clock.
  game.title,game.random,game.player,game.audio=nil,stub.random,stub.player,stub.audio
  Support.game=function() return game end
  local Throw=require("tests.gen4.support.pokeathlon_throw")
  Throw.cart=game.cart
  for _,name in ipairs{"LampJump","RingDrop","SnowThrow"} do
    if not show or show==name then
      local run=Throw.start(name,1)
      local ui,sheet,count,number=run.ui,nil,0,0
      local function flush()
        if not sheet then return end
        number=number+1
        local f=assert(io.open(("%s/%s%d.png"):format(out,name,number),"wb"))
        f:write(sheet:encode("png"):getString());f:close()
        sheet=nil
      end
      game.fieldPanel=true
      for n=1,20000 do
        if game.menu~=ui then break end
        Throw.players[name](ui,ui.scene,n)
        ui:update(1/30)
        local pad=ui.scene and ui.scene.stylus
        if pad then pad.pad=n>1200 end
        if n%every==0 and game.menu==ui then
          game.dualScreen=count%16>=8
          game:draw()
          if not sheet then sheet=love.image.newImageData(512*4,384*6) end
          local at=count%16
          local data=game.canvas:newImageData()
          if at<8 then sheet:paste(data,at%4*512,math.floor(at/4)*384,0,0,512,384)
          else
            sheet:paste(data,at%4*512,768+math.floor((at-8)/4)*768,0,0,512,384)
            sheet:paste(game.bottom:newImageData(),at%4*512,768+math.floor((at-8)/4)*768+384,0,0,512,384)
          end
          count=count+1
          if count%16==0 then flush() end
        end
      end
      flush()
      print(name,run.result and table.concat(run.result," "))
      game.menu,game.fieldPanel=nil,nil
    end
  end
  game.draw=function() end
  love.event.quit()
end
