-- Real GPU playback in an isolated profile. No screenshots or imported
-- assets are test fixtures. Exercise every movie tick and the live layout.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local Prefs=require("src.core.game4.Preferences")
  local Save=require("src.core.SaveData")
  local original=Save.loadOptions()
  local title=assert(game.title)
  local movie=assert(title.opening)
  local function checkCancel()
    local exit=game.returnToLauncher
    game.returnToLauncher=function() error("B returned to the launcher") end
    local opening=title.opening
    local pad=game.input.padBindings.b=="b" and "b" or "a"
    game:keypressed("x")
    game:keyreleased("x")
    game:step(1/60)
    assert(game.input:wasPressed("b"),"keyboard B not delivered")
    game:gamepadpressed(nil,pad)
    game:gamepadreleased(nil,pad)
    game:step(1/60)
    assert(game.input:wasPressed("b"),"controller B not delivered")
    assert(game.title==title and title.mode=="title" and title.opening==opening and not title.exitAt,
      "B skipped the opening or started the game")
    game.returnToLauncher=exit
  end
  local function toggle()
    game:keypressed("f6")
    game:keyreleased("f6")
    assert(Save.loadOptions().dualScreen==game.dualScreen)
  end
  local function capture(name,canvas)
    local dir=os.getenv("HEARTGOLD_DISPLAY_FRAMES")
    if not dir then return end
    local f=assert(io.open(dir.."/"..name..".png","wb"))
    local d=canvas:newImageData()
    f:write(d:encode("png"):getString())
    d:release()
    f:close()
  end
  local probes={[2]=true,[780]=true,[1110]=true,[1464]=true,[1834]=true,
    [2468]=true,[3350]=true,[3752]=true,[3900]=true}
  if game.dualScreen then toggle() end
  checkCancel()
  for _,dual in ipairs({false,true}) do
    if dual then toggle() end
    assert(game.dualScreen==dual)
    for tick=0,movie.duration-1 do
      game.time=title.since+tick/60
      title:update(game,1/60)
      game:draw()
      assert(title.opening==movie,"premature title")
      if probes[tick] then
        capture("opening-"..tick..(dual and "-1" or "-single"),game.canvas)
        if dual then capture("opening-"..tick.."-2",game.bottom) end
      end
    end
  end
  game.time=title.since+movie.duration/60
  title:update(game,1/60)
  assert(not title.opening and not title.exitAt and title.mode=="title")
  game.time=game.time+8
  checkCancel()
  local w,h=love.graphics.getDimensions()
  for _,size in ipairs({{480,640},{961,575},{531,789}}) do
    assert(love.window.updateMode(size[1],size[2],{resizable=true}))
    game:draw()
    local width,height=love.graphics.getDimensions()
    local left,top,scale=Prefs.viewport(true)
    assert(math.min(width/512,height/768)==scale)
    assert(left>=0 and top>=0 and left+512*scale<=width and top+768*scale<=height)
    game:touchpressed(1,left+256*scale,top+192*scale)
    assert(not title.exitAt,"upper display accepted stylus")
    game:mousepressed(left-1,top+576*scale,1,false)
    assert(not title.exitAt,"letterboxing accepted mouse")
  end
  assert(love.window.updateMode(w,h,{resizable=true}))
  game:draw()
  local left,top,scale=Prefs.viewport(true)
  game:touchpressed(1,left+256*scale,top+576*scale)
  assert(title.exitAt,"lower display did not accept stylus")
  toggle()
  assert(not game.dualScreen and title.exitAt,"lost title state on layout change")
  game:applyOptions(original)
  assert(game:writeOptions())
  print("HeartGold display: keyboard and controller B, both opening layouts, title handoff, three live resizes, F6 and touch passed")
end
