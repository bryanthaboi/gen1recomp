-- Pictures of the Pokéathlon. Use a fresh, imported test identity.
--   HG_OUT=/out/pk HG_FROM=1 HG_TO=9000 HG_EVERY=40 hg-driver tests/drivers/heartgold_pokeathlon.lua
-- Plays a course of three Hurdle Dashes by itself and puts every HG_EVERYth
-- frame, both screens one above the other, on sheets of ten. HG_SHOW names
-- other screens instead, joined by +, each with keys to press if need be:
--   HG_SHOW=medals:down,right+event+trophies+course+shop:z+cards
-- maps goes through the rooms of the Dome, and needs its region open.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local first,last=tonumber(os.getenv("HG_FROM") or 1),tonumber(os.getenv("HG_TO") or 1e9)
  local every,show=tonumber(os.getenv("HG_EVERY") or 40),os.getenv("HG_SHOW")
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
  local Data=require("src.core.game4.pokeathlon.Data")
  Data.course=function() return {0,0,0} end

  local sheet,count,number,name
  local function flush()
    if not sheet then return end
    local f=assert(io.open(("%s/%s%03d.png"):format(out,name or "play",number),"wb"))
    f:write(sheet:encode("png"):getString());f:close()
    sheet=nil
  end
  -- wide: the whole picture, four to a sheet, not only the two screens.
  local function shot(wide)
    game:draw()
    local data=game.canvas:newImageData()
    local w,cols=wide and 512 or 256,wide and 2 or 5
    if not sheet then sheet,count,number=love.image.newImageData(w*cols,768),0,(number or 0)+1 end
    sheet:paste(data,count%cols*w,math.floor(count/cols)*384,wide and 0 or 128,0,w,384)
    count=count+1
    if count==cols*2 then flush() end
  end

  if show then
    for part in show:gmatch("[^+]+") do
      local keys
      name,keys=part:match("^(%w+):?(.*)$")
      number=0
      local wide=name=="shop" or name=="cards" or name=="maps"
      if name=="maps" then Support.maps(game,function() shot(true) end)
      else
        local stub=Support.game(game.cart)
        game.player,game.random=stub.player,stub.random
        Support.fill(stub.player)
        local ui=Support.show(game,name)
        local function run(n) for _=1,n do if game.menu==ui then ui:update(1/30) end end end
        run(40);shot(wide)
        for key in keys:gmatch("[^,]+") do
          if game.menu~=ui then break end
          ui:keypressed(key);run(24)
          if game.menu==ui then shot(wide) end
        end
        game.menu,game.fieldPanel=nil,nil
      end
      flush()
    end
    game.draw=function() end
    love.event.quit();return
  end
  local result
  local ui=require("src.core.game4.pokeathlon.Course").open(game,{number=0,supreme=false},function(r) result=r end)
  for n=1,60000 do
    if result or n>last then break end
    Support.autoplay(ui,n)
    ui:update(1/30)
    if n>=first and n%every==0 and not result then shot() end
  end
  flush()
  print("result",result and result.total,result and result.rank,ui.tick)
  game.draw=function() end
  love.event.quit()
end
