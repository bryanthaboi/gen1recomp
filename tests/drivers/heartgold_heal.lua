-- The nurse in Cherrygrove heals a party of six, with pictures of the machine
-- and pixel checks. Use a fresh, imported test identity.
--   HG_HEAL_OUT=/out hg-driver tests/drivers/heartgold_heal.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_HEAL_OUT"),"set HG_HEAL_OUT")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict,game.title=true,nil
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=69,8,13,"up"
  p.starter,p.level,p.dex,p.delivered,p.eggReturned=155,20,true,true,true
  game.player=p
  game:place()
  Roster.prepare(game.cart,p)
  local first=assert(p.party[1])
  for i=2,6 do
    local copy={}
    for k,v in pairs(first) do copy[k]=v end
    p.party[i]=copy
  end
  first.hp=1
  Roster.sync(p)
  local function picture(name)
    game:draw()
    local image=game.canvas:newImageData()
    if name then
      local f=assert(io.open(out.."/"..name..".png","wb"))
      f:write(image:encode("png"):getString())
      f:close()
    end
    return image
  end
  local function changed(a,b)
    local n=0
    a:mapPixel(function(x,y,r,g,b1,al)
      local r2,g2,b2=b:getPixel(x,y)
      if math.abs(r-r2)+math.abs(g-g2)+math.abs(b1-b2)>0.1 then n=n+1 end
      return r,g,b1,al
    end)
    return n
  end
  game.areaTimer,game.toastTimer=0,0
  game:talk()
  local before,placed,flashes,last,most=nil,{},0,nil,0
  local frames,healed=0,false
  while game.events.thread and frames<6000 do
    frames=frames+1
    if not game.world.heal then
      if game.dialog or game.list then game:action("z") end
      if not most or most==0 then before=picture() end
    end
    game:step(1/60)
    local heal=game.world.heal
    if heal then
      if heal.balls>most then
        most=heal.balls
        local image=picture("heal-ball-"..most)
        placed[most]=changed(before,image)
      elseif heal.flash and heal.flash%4==1 and heal.flash<=17 and last~=heal.flash then
        last=heal.flash
        flashes=flashes+1
        picture("heal-flash-"..heal.flash)
      end
      assert(first.hp==1,"the machine finishes before the party is healed")
    elseif most>0 and not healed then
      healed=true
      picture("heal-after")
    end
  end
  print("balls",most,"changed pixels",table.concat(placed," "),"flash pictures",flashes)
  assert(most==6,"six balls")
  for i=2,6 do assert(placed[i]>placed[i-1],"ball "..i.." is visible") end
  assert(flashes>=4,"the balls flash")
  assert(healed and not game.world.heal and first.hp==first.maxHp,"the party is healed")
  print("heartgold_heal passed")
  love.event.quit(0)
end
