-- Pictures of a new level in battle, of the evolution after it and of a Rare
-- Candy. Use a fresh, imported test identity.
--   HG_GROWTH_OUT=/out hg-driver tests/drivers/heartgold_growth.lua
-- HG_GROWTH_DUAL=1 shows both screens.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_GROWTH_OUT"),"set HG_GROWTH_OUT")
  local Inventory=require("src.core.game4.Inventory")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict,game.title=true,nil
  game.options.dualScreen=os.getenv("HG_GROWTH_DUAL")=="1"
  game:applyOptions()
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=33,665,404,"up"
  p.starter=155
  p.party={{species=155,level=13,moves={33,43,108,52},isStarter=true},{species=16,level=5,moves={33,28,16,17}}}
  Roster.prepare(game.cart,p)
  local growth=Roster.mon(game.cart,p.party[1]).growth
  p.party[1].experience=growth.u32(4*14)-1
  p.party[2].item=216
  p.party[2].experience=Roster.mon(game.cart,p.party[2]).growth.u32(4*6)-1
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  local function picture(name)
    game:draw()
    for i,canvas in ipairs({game.canvas,game.dualScreen and game.bottom or nil}) do
      local image=canvas:newImageData()
      local f=assert(io.open(out.."/"..name..(i==2 and "-lower" or "")..".png","wb"))
      f:write(image:encode("png"):getString())
      f:close()
      image:release()
    end
  end
  p.settings[1]=2
  game:startBattle(16,5,function() end)
  local b=game.battle
  b.random=function(n) return math.ceil(n/2) end
  b.foe.hp=1
  local windows,shots,since=0,0,0
  for _=1,60*150 do
    game:step(1/60)
    if not game.battle then break end
    if game.battle.evolution then
      since=since+1
      local scene=game.battle
      if since%12==0 then
        picture(("evolution-%03d"):format(shots))
        shots=shots+1
      end
      if scene.arrow and since%40==0 then scene:keypressed("z") end
    elseif b.phase=="choose" then
      if b.panel then b.panel.onClose(nil) elseif b.options then b.options.answer(true) else b:keypressed("z") end
    elseif b.levelWindow and not b.anim and (not b.printer or b.printer.done) then
      windows=windows+1
      picture("level-"..windows)
      b:keypressed("z")
    end
  end
  assert(not game.battle and p.party[1].species==156,"Cyndaquil evolves after the battle")
  assert(windows==4,"two pages each for two of them, not "..windows)
  print("GROWTH","evolution",shots)

  -- Butterfree wants to learn Confusion.
  p.party[3]=Roster.prepare(game.cart,{party={{species=11,level=10,moves={33,81,106,45}}}})[1]
  local Evolution=require("src.core.game4.Evolution")
  local done
  Evolution.play(game,game.cart,p,p.party[3],12,4,{cancel=true},function() done=true end)
  since,shots=0,0
  for _=1,60*90 do
    game:step(1/60)
    if done then break end
    since=since+1
    local scene=game.battle
    if since>60*18 and since%24==0 then
      picture(("learn-%02d"):format(shots))
      shots=shots+1
      if scene.panel then scene.panel.onClose(2) elseif scene.menu or scene.arrow then scene:keypressed("z") end
    end
  end
  assert(done and p.party[3].moves[2]==93,"Confusion took the second place")
  print("GROWTH","learn",shots)

  -- The Bag, a Rare Candy and someone with four moves.
  p.inventory={["50"]=1}
  p.party[2]=Roster.prepare(game.cart,{party={{species=16,level=4,moves={33,16,17,18}}}})[1]
  local Bag=require("src.core.game4.Bag")
  assert(Inventory.growth(game.cart,50)=="candy")
  local bag=Bag.new(game.cart,p,function() end)
  bag.game,bag.audio=game,game.audio
  game.menu,game.fieldPanel=bag,true
  bag:select(Inventory.pocket(50))
  bag.selection=1
  bag:keypressed("z") bag:keypressed("z")
  bag.party.cursor=2
  bag:keypressed("z")
  shots=0
  for i=1,60*60 do
    game:step(1/60)
    local errand=bag.party and bag.party.errand
    if not errand then break end
    if i%30==0 then
      picture(("candy-%02d"):format(shots))
      shots=shots+1
      if errand.cover then errand.cover.done(2) else bag:keypressed("z") end
    end
  end
  assert(not (bag.party and bag.party.errand),"the candy is done")
  assert(p.party[2].level==5 and p.party[2].moves[2]==28,"Sand-Attack took the second place")
  print("GROWTH","candy",shots)
  love.event.quit(0)
end
