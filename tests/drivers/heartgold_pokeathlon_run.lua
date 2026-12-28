-- Pictures of Pennant Capture (1), Relay Run (6) and Disc Catch (4), played by
-- the hands of tests/gen4/support/pokeathlon_run.lua. Use a fresh, imported
-- test identity.
--   HG_OUT=/out/run HG_EVENTS=1+6+4 HG_FROM=1 HG_TO=9000 HG_EVERY=60 HG_MONS=25+50+249 hg-driver tests/drivers/heartgold_pokeathlon_run.lua
-- Puts both screens one above the other on sheets of ten. HG_PAD=1 plays with
-- the arrows and A instead of a finger. HG_DUAL=1 takes the pictures of a device
-- with two screens, two to a sheet.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local function number(name,default) return tonumber(os.getenv(name) or default) end
  local first,last,every=number("HG_FROM",1),number("HG_TO",1e9),number("HG_EVERY",60)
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
  local Run=require("tests.gen4.support.pokeathlon_run")
  local Data=require("src.core.game4.pokeathlon.Data")
  local sheet,count,page
  if os.getenv("HG_DUAL")=="1" then game.dualScreen=true end
  local function flush(name)
    if not sheet then return end
    local f=assert(io.open(("%s/%s%03d.png"):format(out,name,page),"wb"))
    f:write(sheet:encode("png"):getString());f:close()
    sheet=nil
  end
  local mons
  if os.getenv("HG_MONS") then
    mons={}
    for n in os.getenv("HG_MONS"):gmatch("%d+") do mons[#mons+1]=tonumber(n) end
  end
  for n in (os.getenv("HG_EVENTS") or "1+6+4"):gmatch("%d") do
    local event=tonumber(n)
    math.randomseed(number("HG_SEED",1))
    local stub=Support.game(game.cart,number("HG_SEED",1))
    -- Real sound would hold up a run that is faster than the clock.
    game.title,game.random,game.player,game.audio=nil,stub.random,stub.player,stub.audio
    local run=Run.start(game.cart,require("src.core.game4.pokeathlon.events."..Data.events[event]),nil,{game=game,mons=mons})
    local each=Run.each(event,{pad=os.getenv("HG_PAD")=="1"})
    page=0
    for tick=1,20000 do
      if run.result or tick>last then break end
      each(run.ui)
      run.ui:update(1/30)
      if tick>=first and tick%every==0 and not run.result then
        game:draw()
        local data=game.canvas:newImageData()
        if not sheet then sheet,count,page=love.image.newImageData(1280,768),0,page+1 end
        if game.dualScreen then
          sheet:paste(data,count*640,0,0,0,512,384)
          sheet:paste(game.bottom:newImageData(),count*640,384,0,0,512,384)
        else sheet:paste(data,count%5*256,math.floor(count/5)*384,128,0,256,384) end
        count=count+1
        if count==(game.dualScreen and 2 or 10) then flush("event"..event) end
      end
    end
    flush("event"..event)
    print("event",event,run.result and table.concat(run.result," "))
    game.menu,game.fieldPanel=nil,nil
  end
  game.draw=function() end
  love.event.quit()
end
