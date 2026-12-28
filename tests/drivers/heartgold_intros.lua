-- How the battles of trainers begin, from the real trainers: every opening as
-- one sheet with every second update, the upper screen above the lower one,
-- HG_FROM=22 shows every update of the upper screen from that one on.
-- Use a fresh, imported test identity.
--   HG_OUT=/out [HG_ONLY=falkner,grunt] hg-driver tests/drivers/heartgold_intros.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local g=love.graphics
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Profile=require("src.core.game4.Profile")
  local Trainer=require("src.core.game4.battle.Trainer")
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=33,665,404,"up"
  p.starter,p.spawn,p.money,p.rivalName=155,7,20000,"Silver"
  p.party={{species=157,level=50,moves={33,70},pp={["33"]=35,["70"]=15}},
    {species=20,level=50,moves={33},pp={["33"]=35}}}
  p.badges=0
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world:setPlayer(p)
  game:place()
  game.dualScreen=true
  local hour,date=12,os.date
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour=hour end
    return now
  end
  local first,pair={},nil
  for id=1,736 do
    local ok,trainer=pcall(Trainer.load,game.cart,p,id)
    if ok then
      if trainer.double and #trainer.party>1 then pair=pair or id
      else first[trainer.class]=first[trainer.class] or id end
    end
  end
  local wanted=os.getenv("HG_ONLY")
  local from=tonumber(os.getenv("HG_FROM"))
  local n=0
  local function record(name,class,terrain,at,id)
    if wanted and not (","..wanted..","):find(","..name..",",1,true) then return end
    hour=at or 12
    game.fade=nil
    for _=1,90 do game:update(1/30) end
    game:draw()
    game:challenge("trainer",id or first[class],function() end)
    local battle=assert(game.battle)
    battle.terrain=terrain or battle.terrain
    battle.transition=require("src.core.game4.battle.Intro").new(game,battle)
    local columns,w,h=from and 6 or 10,from and 320 or 192,from and 240 or 144
    local rows=from and 6 or 7
    local sheet=g.newCanvas(columns*w,rows*(from and 1 or 2)*h,{dpiscale=1})
    local i=0
    local function add()
      game:draw()
      g.push("all")
      g.reset()
      g.setCanvas(sheet)
      local tall=from and h or 2*h
      local x,y=i%columns*w,math.floor(i/columns)*tall
      g.draw(game.canvas,x,y,0,w/512,h/384)
      if not from then g.draw(game.bottom,x,y+h,0,w/512,h/384) end
      g.setColor(1,0,0)
      g.rectangle("line",x,y,w,tall)
      g.pop()
      i=i+1
    end
    for _=1,from or 0 do game:update(1/30) end
    while battle.transition and i<columns*rows do
      add()
      for _=1,from and 1 or 2 do if battle.transition then game:update(1/30) end end
    end
    n=n+1
    local f=assert(io.open(("%s/%s.png"):format(out,name),"wb"))
    f:write(sheet:newImageData():encode("png"):getString())
    f:close()
    sheet:release()
    game.battle=nil
  end
  record("day",2);record("night",2,nil,22)
  record("water",2,7);record("water-night",2,7,22)
  record("cave",2,5);record("cave-night",2,5,22)
  record("double",nil,nil,12,pair)
  for i,name in ipairs {"falkner","bugsy","whitney","morty","pryce","jasmine","chuck","clair"} do
    record(name,({66,67,70,72,73,74,75,76})[i])
  end
  for i,name in ipairs {"brock","misty","surge","erika","janine","sabrina","blaine","blue"} do
    record(name,({98,103,104,105,106,107,108,110})[i])
  end
  record("rival",23)
  record("grunt",55);record("petrel",118);record("proton",117);record("archer",116);record("ariana",114)
  record("boss",124);record("kimono",47);record("will",87)
  -- The way back: the battle is won at once, then every update.
  if not wanted or (","..wanted..","):find(",back,",1,true) then
    game:challenge("trainer",first[2],function() end)
    game.battle.onEnd("won")
    local sheet=g.newCanvas(1536,576,{dpiscale=1})
    for i=0,7 do
      game:draw()
      g.push("all")
      g.reset()
      g.setCanvas(sheet)
      g.draw(game.canvas,i%8*192,0,0,192/512)
      g.draw(game.bottom,i%8*192,144,0,192/512)
      g.pop()
      game:update(1/30)
    end
    n=n+1
    local f=assert(io.open(out.."/back.png","wb"))
    f:write(sheet:newImageData():encode("png"):getString())
    f:close()
  end
  print("HeartGold battle openings: "..n.." sheets")
end
