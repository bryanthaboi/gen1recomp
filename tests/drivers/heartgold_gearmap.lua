-- Pictures of the Pokégear's Map Card with the roaming Pokémon, before and
-- after Kanto is on it, at both sizes and on one and two screens. Use a
-- fresh, imported test identity.
--   HG_OUT=/out/gearmap hg-driver tests/drivers/heartgold_gearmap.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Gear=require("src.core.game4.Gear")
  local Strip=require("tests.gen4.support.gear")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.map,p.x,p.z,p.dir,p.starter=60,694,398,"down",155
  p.gear,p.mapCard,p.radioCard=true,true,true
  p.party={{species=155,level=30,moves={33},pp={["33"]=35}}}
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player,game.strict=nil,p,true
  game:place()
  game.fade,game.areaTimer=nil,0
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    local function save(canvas,suffix)
      local f=assert(io.open(("%s/%02d-%s%s.png"):format(out,n,name,suffix),"wb"))
      f:write(canvas:newImageData():encode("png"):getString())
      f:close()
    end
    save(game.canvas,"")
    if game.dualScreen then save(game.bottom,"-lower") end
  end
  local function open()
    game.menu=Gear.new(game.cart,p,function() game.menu=nil end)
    game.menu.game,game.menu.audio=game,{effect=function() end}
    Strip.to(game.menu,"map")
  end
  local function press(key,times)
    for _=1,times or 1 do game.menu:keypressed(key);game.menu:update(1/30);game.menu:update(1/30) end
  end
  for _,dual in ipairs({false,true}) do
    game.dualScreen=dual
    p.mapUnlock,p.flags["2480"]=0,nil
    p.roamers={["0"]={active=true,map=34},["1"]={active=true,map=40}}
    open();shot("johto")
    press("left",8);shot("cursor")
    game.menu:keypressed("select");game.menu:update(1/15);shot("growing")
    game.menu:update(1/15);shot("large")
    p.mapUnlock=2
    for flag=0x9B0,0x9D3 do p.flags[tostring(flag)]=true end
    p.roamers={["0"]={active=true,map=34},["1"]={active=true,map=40},["2"]={active=true,map=9},["3"]={active=true,map=17}}
    open();press("right",13);press("up");shot("kanto")
    press("right",9);shot("east")
    game.menu:keypressed("right");game.menu:update(1/30);shot("scrolling")
  end
  print("HeartGold Map Card: "..n.." pictures")
end
