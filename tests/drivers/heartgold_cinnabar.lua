-- Pictures of Cinnabar Island, Route 20, the Seafoam Islands and Blaine's Gym:
-- the maps, Blue on his way home, a boulder and a block of ice in motion, a
-- helper of Blaine's stepping aside, and Articuno and Blaine in battle. The
-- maps are opened here even while their region is shut. Use a fresh, imported
-- test identity.
--   HG_OUT=/out/cinnabar hg-driver tests/drivers/heartgold_cinnabar.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do Maps[id]=row end
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Profile=require("src.core.game4.Profile")
  local ISLAND,CENTER,ROUTE,FIRST,B1F,B2F,B3F,B4F,GYM=57,508,92,146,453,454,455,456,457
  -- Files that the cache doesn't have yet come from the cartridge itself.
  local whole
  local read=game.cart.read
  function game.cart.read(path)
    local ok,bytes=pcall(read,path)
    if ok and bytes then return bytes end
    if not whole then
      local f=assert(io.open(os.getenv("HEARTGOLD_ROM"),"rb"))
      whole=require("src.import.gen4.Cart").open(f:read("*a"))
      f:close()
    end
    return whole.read(path)
  end
  local date,weekday=os.date,0
  os.date=function(format,...)
    local d=date(format,...)
    if format=="*t" then d.hour,d.wday=12,weekday+1 end
    return d
  end
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=CENTER,8,13,"up"
  p.starter,p.spawn=155,20
  p.party={{species=157,level=66,moves={57,70,38,53},pp={["57"]=15,["70"]=15,["38"]=15,["53"]=15}}}
  Profile.prepare(p)
  for b=0,13 do Profile.giveBadge(p,b) end
  p.vars[tostring(0x4135)]=6
  for _,id in ipairs({638,666,761}) do p.flags[tostring(id)]=true end
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  game.world:setPlayer(p)
  game:place()
  local challenge,wild=game.challenge,game.startBattle
  game.challenge=function(_,_,_,after) after("won") end
  game.startBattle=function(_,_,_,after) if after then after("won") end end
  local n=0
  local function picture(canvas,name)
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,n,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name)
    game:draw()
    n=n+1
    picture(game.canvas,name)
    if game.dualScreen and game.bottom then picture(game.bottom,name.."-lower") end
  end
  local function play(found,seconds)
    for _=1,(seconds or 60)*30 do
      if found and found() then return true end
      if game.dialog and not game:isPrinting() then game:action("z") end
      game:update(1/30)
      if not found and not game.events.thread and not game.motion and not game.slide and not game.dialog
        and not game.fade then return true end
    end
    error("The scene did not end")
  end
  local function printed() return game.dialog and not game:isPrinting() end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    play()
    game.areaTimer=0
    game:draw()
  end
  local function see(name,map,x,z,dir) go(map,x,z,dir or "down");shot(name) end
  local function walk(way)
    local names={U="up",D="down",L="left",R="right"}
    for letter in way:gmatch("%a") do
      p.dir=names[letter]
      game:walk(p.dir)
      play()
    end
  end

  see("island",ISLAND,1036,502);see("shore",ISLAND,1030,504);see("center",CENTER,8,14,"up")
  p.vars[tostring(0x4135)]=7
  go(ISLAND,1036,495,"up");shot("blue")
  game:action("z");play(printed);shot("blue-talks")
  local blue=game.world:object(ISLAND,0)
  play(function() return blue.z==497 end);shot("blue-leaves")
  play();shot("blue-gone")
  p.vars[tostring(0x4135)]=6
  see("route20-east",ROUTE,1127,503);see("route20-west",ROUTE,1113,497,"up")
  see("first-east",FIRST,55,25,"up");see("first-west",FIRST,9,8)

  go(B1F,40,17,"up");shot("boulder")
  p.flags["2402"]=true
  game:walk("up")
  assert(game.motion and game.motion.boulder,"The boulder moves")
  for _=1,8 do game:update(1/30) end
  shot("boulder-moves");play();shot("boulder-moved")
  weekday=2
  see("cameron",B1F,33,14,"up")
  weekday=0
  see("ice",B2F,30,8,"right")
  go(B2F,42,22,"up")
  walk("ULLL");p.y=64;shot("bridge")
  see("under",B2F,33,17)
  see("blocks",B3F,34,20,"left")
  walk("LL")
  game:walk("down")
  local pushed
  for _=1,200 do
    if game.motion and game.motion.block then pushed=true;break end
    game:update(1/30)
  end
  if pushed then for _=1,8 do game:update(1/30) end;shot("block-moves") end
  play();shot("block-moved")
  see("lowest",B4F,28,14);see("falls",B4F,12,20)
  see("articuno-far",B4F,27,25,"up");see("articuno",B4F,27,23,"up")

  see("gym-door",GYM,14,24,"up");see("gym-middle",GYM,13,18,"up");see("gym-far",GYM,9,14,"up")
  go(GYM,20,15,"up");shot("helper")
  game:action("z");play(printed);shot("helper-talks")
  play();shot("helper-aside")
  go(GYM,13,13,"up");shot("blaine")
  game:action("z");play(printed);shot("blaine-talks")
  play(function() return p.badgeSet["14"] end)
  play(printed);shot("badge")
  play();shot("blaine-after")
  weekday=4
  p.contacts["30"]=true
  see("blaine-island",ISLAND,1034,505,"right")

  -- The battles, from their first pictures to the first command.
  local function fight(name,start)
    start()
    for frame=1,900 do
      if frame%45==1 and frame<500 then shot(("%s-%03d"):format(name,frame)) end
      if not game.battle then break end
      if game.battle.phase=="choose" then shot(name.."-command");break end
      if frame%10==0 then game:action("z") end
      game:update(1/30)
    end
    game.battle=nil
  end
  game.challenge,game.startBattle=challenge,wild
  go(B4F,27,23,"up")
  fight("wild",function() game:startBattle(144,50,function() end) end)
  go(GYM,13,13,"up")
  fight("leader",function() game:challenge("trainer",259,function() end) end)
  print("HeartGold Cinnabar: "..n.." pictures")
end
