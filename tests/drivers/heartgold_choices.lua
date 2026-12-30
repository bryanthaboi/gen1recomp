-- Pictures of the big answer buttons in the Celadon Prize Corner and of the
-- title's screens that delete the save, on two screens and on one. Use a
-- fresh, imported test identity.
--   HG_OUT=/out hg-driver tests/drivers/heartgold_choices.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Delete=require("src.core.game4.title.Delete")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict=true
  local n=0
  local function picture(name)
    game:draw()
    n=n+1
    for i,canvas in ipairs({game.canvas,game.dualScreen and game.bottom or nil}) do
      local f=assert(io.open(("%s/%02d-%s%s.png"):format(out,n,name,i==2 and "-lower" or ""),"wb"))
      f:write(canvas:newImageData():encode("png"):getString())
      f:close()
    end
  end
  local title=game.title
  for _,dual in ipairs({true,false}) do
    game.options.dualScreen=dual
    game:applyOptions()
    game.title=nil
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir,p.starter=382,3,3,"up",155
    p.coins,p.inventory=5000,{["444"]=1}
    p.party={{species=155,level=30,moves={33}}}
    p.settings=p.settings or {2,1,0}
    p.settings[1]=2
    game.player=p
    game:place()
    p.map,p.x,p.z,p.dir,p.y=382,3,3,"up",nil
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    Roster.prepare(game.cart,p)
    game.fade,game.areaTimer=nil,0
    local function until_(what)
      for i=1,2000 do
        if what() then for _=1,3 do game:step(1/60) end return end
        if i%20==0 and game.dialog and not game.prompt and not game:isPrinting() then game:advance("z") end
        game:step(1/60)
      end
      error("It never came")
    end
    local function asked() return game.prompt and not game.pages[1] and not game:isPrinting() end
    game:talk()
    until_(function() return game.list end) picture("kinds")
    local first=game.list
    game:action("z") game:step(1/60)
    until_(function() return game.list and game.list~=first end) picture("machines")
    game:action("down") game:action("down") game:action("down") picture("cancel")
    game:action("up") game:action("up") game:action("left") game:action("up")
    game:action("z")
    until_(asked) picture("sure")
    game:action("z") for _=1,10 do game:step(1/60) end picture("pressed")
    game.events.thread,game.dialog,game.pages,game.prompt,game.list,game.pressing,game.menuAway=nil,nil,{},nil,nil,nil,nil
    -- The title.
    game.title=title
    title.intro,title.opening=nil,nil
    title.mode,title.delete="delete",Delete.open(game)
    local screen=title.delete
    local function wait(frames) for _=1,frames do screen:update(1/60) end end
    wait(150) picture("delete-ask")
    screen:action("up") wait(2) picture("delete-yes")
    screen:action("z") wait(200) picture("delete-really")
    screen:action("z") wait(200) screen:action("z") wait(200) picture("delete-really-ask")
    screen:show(screen.text:message(7,2)) screen.question,screen.ball=nil,screen.tick picture("deleting")
    title.delete,title.mode=nil,"title"
  end
  print("HeartGold choices: "..n.." pictures")
  love.event.quit(0)
end
