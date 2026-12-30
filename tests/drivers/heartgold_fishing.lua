-- Pictures of a rod in use in each direction, from the water and on the
-- Bicycle, and the battle that follows in a cave. Each row is one cast.
--   HG_FISHING_OUT=/out hg-driver tests/drivers/heartgold_fishing.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_FISHING_OUT"),"set HG_FISHING_OUT")
  local Fishing=require("src.core.game4.field.Fishing")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict,game.title,game.speedOverride=true,nil,1
  game.options.heartgoldZoom,game.options.dualScreen=0,false
  game:applyOptions()
  local shots={}
  local function picture() game:draw();shots[#shots+1]=game.canvas:newImageData() end
  -- With the first roll of 100 a bite, with the last nobody else sees it.
  local dice
  game.world.random=function(n)
    if n==100 then return table.remove(dice,1) or 100 end
    return 1
  end
  local function place(map,x,z,dir,travel,lyra)
    local p=Profile.new(lyra and 97 or 0,lyra and "Lyra" or "Ethan")
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.canSave=155,20,true,true,true,true
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player=p
    p.map,p.x,p.z,p.dir=map,x,z,dir
    game:place()
    p.map,p.x,p.z,p.dir,p.y,p.travel=map,x,z,dir,nil,travel
    Roster.prepare(game.cart,p)
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    if not travel then
      local d=({up={0,1},down={0,-1},left={1,0},right={-1,0}})[dir]
      game.follower={x=x+d[1],z=z+d[2],dir=dir}
    end
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    dice={1,1,100}
    assert(not Fishing.refusal(game),"no water in front")
  end
  local function run(updates) for _=1,2*updates do game:step(1/60) end end
  for _,v in ipairs({{67,571,389,"up"},{99,9,43,"down"},{36,465,361,"left"},{60,700,398,"right"},
      {60,700,398,"right",nil,true},{60,702,398,"right","surf"},{60,700,398,"right","bike"}}) do
    place(unpack(v,1,6))
    Fishing.start(game,445)
    run(3);picture()
    run(22);picture()
    run(43);picture()
    game.fishing:tap()
    run(17)
    assert(game.dialog==game.dialogue:message(40,52),"nothing was landed")
    game.textTime=math.huge;picture()
  end
  -- The cave battle stands on water.
  place(99,9,43,"down")
  game:draw() -- the wipe starts from the last picture
  Fishing.start(game,445)
  run(68);game.fishing:tap();run(18)
  game.textTime=math.huge;game:advance("z")
  run(8)
  assert(game.battle and game.battle.fishing,"no battle")
  picture();run(20);picture();run(100);picture();run(120);picture()
  local w,h=shots[1]:getDimensions()
  local sheet=love.image.newImageData(w*4,h*#shots/4)
  for i,image in ipairs(shots) do sheet:paste(image,(i-1)%4*w,math.floor((i-1)/4)*h,0,0,w,h) end
  local function save(image,name)
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
  end
  save(sheet,"fishing")
  -- The button on the lower screen.
  game.options.dualScreen=true
  game:applyOptions()
  place(60,700,398,"right")
  game.battle=nil
  Fishing.start(game,445)
  run(20)
  game:draw()
  save(game.bottom:newImageData(),"button")
  print("HeartGold: fishing, "..#shots.." pictures")
  love.event.quit(0)
end
