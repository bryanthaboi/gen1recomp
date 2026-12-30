-- Pictures of the Bug-Catching Contest on both screens: the Park with the lower
-- menu, the start menu, the battle, the two screens after a catch and the
-- judging. Use a fresh, imported test identity.
--   HG_CONTEST_OUT=/out hg-driver tests/drivers/heartgold_bugcontest.lua
-- HG_CONTEST_DUAL=0 shows a single screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_CONTEST_OUT"),"set HG_CONTEST_OUT")
  -- The region may still be closed. World made its list when it was loaded.
  local Maps=require("src.core.game4.Maps")
  local World=require("src.core.game4.World")
  if not Maps[487] then
    Maps[487]=Maps.all[487]
    for i=1,20 do
      local name,value=debug.getupvalue(World.info or World.camera,i)
      if name=="maps" then value[487]=Maps[487] end
    end
  end
  local BugContest=require("src.core.game4.field.BugContest")
  local ContestBattle=require("src.core.game4.battle.BugContest")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Swap=require("src.core.game4.BugContestSwap")
  game.strict,game.title=true,nil
  game.options.dualScreen=os.getenv("HG_CONTEST_DUAL")~="0"
  game:applyOptions()
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=487,40,80,"up"
  p.starter,p.dex,p.gear,p.bag,p.trainerCard,p.canSave,p.optionsButton=155,true,true,true,true,true,true
  p.party={{species=155,level=18,moves={33,43,108,52},isStarter=true},{species=16,level=9,moves={33}}}
  Roster.prepare(game.cart,p)
  Profile.prepare(p)
  for _,id in ipairs({"2451","2454","590","351"}) do p.flags[id]=true end
  p.vars[tostring(0x4118)],p.vars[tostring(0x40F7)]=1,1
  p.clock=os.time()
  p.settings[1]=2
  game.player=p
  BugContest.start(game,2)
  game:place()
  game.fade,game.areaTimer=nil,0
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
  local function steps(n) for _=1,n do game:step(1/30) end end
  local function until_(what,done)
    for _=1,30*60 do
      if done() then return end
      game:step(1/30)
    end
    error("never: "..what)
  end
  steps(20)
  picture("park")
  game:action("escape")
  steps(5)
  picture("menu")
  game.menu=nil

  -- One catch after another. Each is a real battle with a sure Ball.
  local function catch(species,level,name)
    game:startBattle(species,level)
    local b=game.battle
    assert(b.contest,"a battle of the Contest")
    b.random=function(low,high) return not low and 0 or high and low or 1 end
    until_("the commands",function()
      if b.phase~="choose" then
        if b.arrow or not b.anim then b:keypressed("z") end
        return
      end
      return true
    end)
    if b.menu=="field" then b:_select() end
    steps(3)
    picture(name.."-commands")
    b.cursor=2
    b:keypressed("z")
    until_("the swap screen",function()
      if getmetatable(game.menu)==Swap then return true end
      if game.battle and game.time%0.5<0.034 then game.battle:keypressed("z")
      elseif game.menu and game.menu.registering then game.menu.onClose() end
    end)
    return game.menu
  end
  local swap=catch(10,9,"first")
  until_("the text",function() return swap.phase=="wait" end)
  picture("first-kept")
  swap:keypressed("z")
  until_("the field",function() return game:roaming() and not game.motion end)
  steps(10)
  picture("park-caught")
  p.contest.balls=9
  swap=catch(123,14,"second")
  until_("the question",function() return swap.phase=="ask" end)
  steps(4)
  picture("question")
  swap:keypressed("down")
  steps(2)
  picture("question-no")
  swap:keypressed("up")
  swap:keypressed("z")
  until_("the slide",function() return swap.phase=="slide" end)
  steps(4)
  picture("sliding")
  until_("the end",function() return swap.phase=="wait" end)
  picture("released")
  swap:keypressed("z")
  until_("the field",function() return game:roaming() and not game.motion end)
  game:action("escape")
  steps(5)
  picture("menu-caught")
  game.menu=nil

  -- Time runs out, and the judging.
  p.contest.elapsed=20
  until_("time up",function() return game.dialog end)
  steps(60)
  picture("time-up")
  local shot,last=0,nil
  for _=1,30*150 do
    game:step(1/30)
    if not p.contest and game:roaming() and not game.motion then break end
    if game.namingScreen then
      picture("naming")
      game.namingScreen=nil
      break
    end
    if game.dialog and game.dialog~=last and game.textTime>4 then
      last=game.dialog
      shot=shot+1
      picture(("judging-%02d"):format(shot))
    end
    if game.dialog and game.time%0.7<0.034 then game:action("z") end
  end
  print("CONTEST",shot,p.map)
  assert(shot>3 and p.map==96,"the judging")
  love.event.quit(0)
end
