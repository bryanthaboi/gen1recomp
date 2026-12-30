-- Pictures of the screens that forget and teach moves, with one screen and
-- with two. With goldenrod2 open also of Goldenrod's last houses and the
-- station: Eevee gets a name and the Name Rater another, by the pad alone.
-- Use a fresh, imported test identity.
--   HG_OUT=/out hg-driver tests/drivers/heartgold_services.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local ForgetMove=require("src.core.game4.ForgetMove")
  local Relearner=require("src.core.game4.MoveRelearner")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.starter=155
  p.party={{species=149,level=62,moves={57,200,19},pp={["57"]=9},nickname="Dragon",item=217,hp=60},
    {species=157,level=55,moves={52,53,98,29},pp={},status="burn"},
    {species=155,level=9,moves={33,43},pp={}},{species=32,level=20,moves={33},pp={}}}
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  p.map,p.x,p.z,p.dir=185,8,13,"up"
  game:place()
  game.fade,game.areaTimer=nil,0
  game.events.thread=nil
  game.audio.fanfarePlaying=function() return false end
  local n=0
  local function save(canvas,name)
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,n,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name)
    game:draw()
    n=n+1
    save(game.canvas,name)
    if game.dualScreen then save(game.bottom,name.."-lower") end
  end
  -- Keys, places on the lower screen, names of pictures ("@name") and numbers
  -- of ticks, in turn. Without a number everything settles before the next.
  local function play(new,steps)
    local over
    game.menu=new(function(value) over,game.menu=true,nil;print("result",value) end)
    game.fieldPanel=true
    for i,step in ipairs(steps) do
      if over then error("closed before step "..i) end
      if type(step)~="number" and type(steps[i-1])~="number" then game.menu:update(30) end
      if type(step)=="number" then game.menu:update(step/30)
      elseif type(step)=="table" then game.menu:mousepressed(step[1]*2,step[2]*2,1)
      elseif step:match("^@") then shot(step:sub(2))
      else game.menu:keypressed(step) end
      if type(step)=="table" or type(step)=="string" and not step:match("^@") then game.menu:update(1/30) end
    end
    game.menu=nil
  end
  for _,two in ipairs({true,false}) do
    game.options.dualScreen=two;game:applyOptions()
    local tag=two and "two-" or "one-"
    local function name(s) return "@"..tag..s end
    play(function(done) return ForgetMove.new(game,p.party[1],nil,done) end,
      {name("deleter"),"down",name("deleter-second"),"z",name("deleter-sure"),"z",2,name("deleter-flash")})
    play(function(done) return ForgetMove.new(game,p.party[2],434,done) end,
      {name("forget"),"up",name("forget-new"),"up","z",name("forget-sure")})
    play(function(done) return ForgetMove.new(game,p.party[1],434,done) end,{"z",name("forget-hm")})
    play(function(done) return Relearner.new(game,p.party[2],nil,done) end,
      {name("list"),"down","down","down","down",name("scrolled"),{20,50},name("touched"),{140,180},3,
       name("teach-flash"),40,name("trying"),"z","z",name("make-room"),"z",9,name("picked"),"z","z",
       name("sure-forget"),"z",20,name("counting"),"z","z","z",name("learned"),"z"})
    play(function(done) return Relearner.new(game,p.party[1],434,done) end,
      {name("tutor"),"z",name("tutor-ask"),"down",name("tutor-no"),"z","down",name("return")})
    play(function(done) return Relearner.new(game,p.party[4],nil,done) end,{name("short"),"x",name("give-up")})
  end
  if game.world.names[203] then
    game.options.dualScreen=true;game:applyOptions()
    local at=game.scene.lighting.at
    function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
    local function place(map,x,z,dir)
      p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
      game:place()
      game.fade,game.areaTimer,game.toastTimer,game.dialog,game.pages=nil,0,0,nil,{}
      for _=1,30 do game:update(1/60) end
    end
    local function press(key)
      game:keypressed(key);game:keyreleased(key)
    end
    -- One press of A at a time until a message starts with this, or a menu opens.
    local function until_(what)
      for _=1,3000 do
        game:update(1/60)
        if type(what)~="string" and what() then return end
        if type(what)=="string" then
          if game.dialog and game.dialog:find(what,1,true) then
            for _=1,240 do game:update(1/60) end
            return
          end
          if game.dialog then press("z") end
        elseif game.dialog then press("z") end
      end
      error("Waited for "..tostring(what)..", got "..tostring(game.dialog))
    end
    local function done() return not game.events.thread and not game.dialog end
    p.party={p.party[1],p.party[2]};p.party[1].otId=nil
    p.flags["574"]=false;p.vars["16653"]=1
    place(203,8,6,"up");shot("bill")
    press("z");until_("take");shot("bill-asks")
    until_("received");shot("bill-eevee")
    until_("nickname");shot("bill-name")
    local function typing() return game.namingScreen end
    local function name(keys)
      until_(typing)
      for key in keys:gmatch("%S+") do
        for _=1,20 do game:update(1/60) end
        press(key)
      end
    end
    name("z right z");shot("bill-typing")
    name("escape z");until_("seven");shot("bill-thanks")
    until_(done)
    assert(#p.party==3 and p.party[3].nickname=="AB","Eevee's name")
    place(206,5,4,"up");shot("rater")
    press("z");until_("critique");shot("rater-which")
    until_(function() return game.menu end)
    press("right")
    for _=1,60 do game:update(1/60) end
    shot("rater-party")
    press("z");until_("decent");shot("rater-asks")
    name("down z escape z");until_("Done");shot("rater-done")
    until_(done)
    assert(p.party[2].nickname=="K","the new name")
    place(204,5,6,"up");press("z");until_("Pok");shot("friends");until_(done)
    place(205,8,7,"up");shot("corner")
    place(197,6,9,"up");shot("station")
    press("z");until_("train");shot("station-closed");until_(done)
    p.flags["280"]=true
    place(197,6,7,"up");shot("station-open")
    press("up")
    until_("gate for");shot("station-gate")
  end
  love.event.quit(0)
end
