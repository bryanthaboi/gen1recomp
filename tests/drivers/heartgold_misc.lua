-- Pictures of small things on many screens: the French Pikachu in the Pokédex,
-- Spinda's spots, Chatter, the strip of the Pokégear, Options and what the
-- title screen hides. In an isolated heartgold-test-* identity:
--   HEARTGOLD_BATTLE_FRAMES=/out/p hg-driver tests/drivers/heartgold_misc.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_misc must run in a heartgold-test-* profile")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Seen=require("src.core.game4.dex.Seen")
  local Strip=require("tests.gen4.support.gear")
  local Chatot=require("src.core.game4.Chatot")
  local dir=assert(os.getenv("HEARTGOLD_BATTLE_FRAMES"),"Set HEARTGOLD_BATTLE_FRAMES")
  local g=love.graphics
  game.strict,game.title=true,nil

  local p=Profile.new(0,"ETHAN")
  Profile.prepare(p)
  p.map,p.x,p.z,p.dir,p.starter=33,665,404,"up",155
  p.dex,p.nationalDex,p.gear,p.bag,p.trainerCard,p.canSave,p.optionsButton=true,true,true,true,true,true,true
  p.mapCard,p.radioCard,p.contacts=true,true,{["0"]=true,["1"]=true,["2"]=true}
  p.party={
    {species=327,level=20,moves={33,95},isStarter=true,pid=0x12345678,otId=1,metLocation=126,metLevel=5,metDate="2026-01-02"},
    {species=441,level=30,moves={448,64},pid=9},
    {species=25,level=20,moves={84},language=3,nickname="Volty",ot="SURGE",otId=9,pid=77},
  }
  for id=1,60 do Seen.catch(p,{species=id,gender=id%2}) end
  for _,mon in ipairs(p.party) do Seen.catch(p,mon) end
  Seen.catch(p,{species=25,gender=0,language=7})
  Roster.prepare(game.cart,p)
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end

  local shots={}
  local function run(n) for _=1,n do game:update(1/60) end end
  local function take()
    game:draw()
    local picture=g.newCanvas(256,game.dualScreen and 384 or 192,{dpiscale=1})
    g.push("all")
    g.reset()
    g.setCanvas(picture)
    g.draw(game.canvas,0,0,0,.5,.5)
    if game.dualScreen then g.draw(game.bottom,0,192,0,.5,.5) end
    g.pop()
    shots[#shots+1]=picture
  end
  local function press(key,frames)
    game:keypressed(key)
    run(2)
    game:keyreleased(key)
    run(frames or 30)
  end
  local function shot(key,frames) press(key,frames);take() end
  local function save(name)
    local w,h=0,0
    for _,picture in ipairs(shots) do w,h=w+260,math.max(h,picture:getHeight()) end
    local sheet=g.newCanvas(w,h,{dpiscale=1})
    g.push("all")
    g.reset()
    g.setCanvas(sheet)
    for i,picture in ipairs(shots) do g.draw(picture,(i-1)*260,0);picture:release() end
    g.pop()
    local data=sheet:newImageData()
    local f=assert(io.open(dir.."/"..name..".png","wb"))
    f:write(data:encode("png"):getString())
    f:close()
    shots={}
  end
  local function close() game.menu,game.fieldPanel=nil,nil end

  local scenes={}
  function scenes.dex(two)
    game.menu=require("src.core.game4.Dex").new(game.cart,p,close)
    game.menu.game,game.menu.audio,game.fieldPanel=game,game.audio,true
    local dex=game.menu
    run(60)
    press("return",90)
    for _=1,400 do
      if dex.entries[dex.first*15+dex.cursor+1]==25 then break end
      press("right",6)
    end
    take()
    shot("tab",20)
    shot("tab",20)
    if not two then shot("tab",20) end
    close()
    require("src.core.game4.Dex").resume=nil
  end
  function scenes.spinda(two)
    game.menu=require("src.core.game4.Party").new(game.cart,p,close)
    game.menu.game,game.menu.audio,game.fieldPanel=game,game.audio,true
    run(10)
    press("return",10)
    shot("return",60)
    if not two then shot("tab",10);press("tab",10) end
    close()
  end
  -- Two of them, whose personalities differ.
  function scenes.battle()
    game:startBattle(327,20,function() end,nil,nil,{scripted=true})
    for _=1,3000 do
      run(1)
      if game.battle.phase=="choose" then break end
    end
    run(30) take()
    game.battle=nil
    if game.fade then run(30) end
  end
  function scenes.chatter()
    -- A microphone that hears a loud tone.
    local before=Chatot.recorder
    Chatot.recorder=function()
      return {rate=8000,samples={},poll=function(self) self.heard=true;return true end,
        finish=function() return Chatot.encode({.5,-.5,.5,-.5}) end}
    end
    require("src.core.game4.field.MenuMoves").use(game,{move=448,script=8900},2)
    for _=1,1200 do
      run(1)
      if game.dialog then game.textTime=1e9 end
      if game.dialog and (_%90==0) then take();press("z",1) end
      if not game.events.thread or #shots>7 then break end
    end
    for _=1,20 do if game.dialog then press("z",30) end end
    Chatot.recorder=before
  end
  function scenes.gear()
    local menu=require("src.core.game4.FieldMenu").new(game)
    game.menu,menu.cursor,p.gearCard=menu,4,nil
    press("z",40)
    take()
    local gear=assert(menu.panel,"The Pokégear didn't open")
    press("left",10) take()
    gear:keypressed("z") run(5) take() run(9) take() run(10) take() run(20) take()
    Strip.to(gear,"radio") take()
    game.menu=nil
  end
  function scenes.options()
    local menu=require("src.core.game4.FieldMenu").new(game)
    game.menu,menu.options=menu,require("src.core.game4.Options").new(game)
    run(3) take() run(10)
    shot("up",10)
    game:keypressed("z") run(4) take() run(6) take() run(5) take()
    game:keyreleased("z")
    run(20)
    assert(not menu.options,"Options is still there")
    game.menu=nil
  end
  function scenes.title(two)
    local Title=require("src.core.game4.Title")
    local player=game.player
    game.title=setmetatable({mode="service",since=game.time},Title)
    local before,loud=Chatot.recorder,0
    Chatot.recorder=function()
      return {rate=8056,samples={},poll=function(self)
        for _=1,134 do self.samples[#self.samples+1]=loud end
        self.heard=true
        return true
      end,finish=function() end}
    end
    require("src.core.game4.title.MicTest").open(game,function() end)
    run(30) take()
    loud=.3 run(60) take()
    loud=.8 run(30) take()
    game:keypressed("x") run(3) take()
    game:keyreleased("x")
    run(60)
    Chatot.recorder,game.title,game.player=before,nil,player
  end
  local only=os.getenv("HG_MISC_ONLY") or "dex spinda battle chatter gear options title"
  for _,two in ipairs({true,false}) do
    if (game.dualScreen or false)~=two then press("f6",2) end
    for name in only:gmatch("%S+") do
      scenes[name](two)
      save(name..(two and "-two" or "-one"))
    end
  end
  print("heartgold_misc: ok")
end
