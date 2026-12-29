-- P.athlete: the hands that play a course of the Pokéathlon in the route
-- driver. They choose the three Pokémon with keys, look at each event and move
-- a finger on the touch screen, which the game sees as the mouse.
local Preferences=require("src.core.game4.Preferences")
-- The hands of the event tests, by the number of the event.
local names={[2]={"players","CirclePush"},[3]={"players","BlockSmash"},[9]={"players","GoalRoll"},
  [5]={"throw","LampJump"},[7]={"throw","RingDrop"},[8]={"throw","SnowThrow"}}
-- load is how many pennants are taken home at once.
local function hand(event,load)
  local base,name="tests.gen4.support.pokeathlon_",names[event]
  if name then
    local list=require(base..name[1])
    return (list.players or list)[name[2]]
  end
  local Run=require(base.."run")
  local own={load=load}
  return function(ui,scene)
    if scene.phase=="race" then Run.hands[event](ui,scene,own) else Run.finger(ui);own.plan=nil end
  end
end

return function(game,P)
  if P.athlete then return P.athlete end
  local A={}
  P.athlete=A
  -- Where a point of the touch screen is in the window.
  -- A.large says that a screen shows it alone and twice as large.
  local function window(x,y)
    if game.dualScreen then x,y=x*2,y*2+384 elseif A.large then x,y=x*2,y*2 else x,y=x+128,y+192 end
    local left,top,scale=Preferences.viewport(game.dualScreen)
    return left+(x+.5)*scale,top+(y+.5)*scale
  end
  local at
  love.mouse.isDown=function() return at~=nil end
  love.mouse.getPosition=function() return at[1],at[2] end
  -- Puts the finger there or moves it. Without a place it is lifted.
  local function finger(x,y)
    if not x then at=nil return end
    local fresh=not at
    at={window(math.max(0,math.min(255,math.floor(x))),math.max(0,math.min(191,math.floor(y))))}
    if fresh then game:mousepressed(at[1],at[2],1) end
  end
  A.finger=finger
  -- The hands of the tests hold ui.finger, so they get a screen of their own.
  local function wrap(ui)
    return setmetatable({},{__index=function(_,key)
      if key=="touching" or key=="finger" or key=="down" then return nil end
      return ui[key]
    end})
  end
  -- Three hurdles come at once, one for each lane.
  local function jump(scene)
    if scene.phase~="race" or at then return finger() end
    for i,runner in ipairs(scene.runners) do
      if runner.state=="run" and not runner.finished then
        for _,h in ipairs(runner.hurdles) do
          local y=120-runner.radius
          if h.standing and y>=h.y and y-24<h.y then return finger(({48,128,208})[i],130) end
        end
      end
    end
  end
  -- S.screen while a course goes on. A.team is the places of the three in the
  -- party, A.course what the scenes share, for the driver to look at.
  local seen,mine,last
  local function key(name) P.tap(name);P.tick() end
  local function turn(ui)
    local scene=ui.scene
    if scene.picked then
      local count=0
      for i=0,2 do if scene.picked[i] then count=count+1 end end
      if next(ui.fades) or scene.leaving then P.tick()
      elseif A.cancel then key("x")
      elseif scene.question or scene.panel=="place" then key("z")
      elseif scene.panel~="party" then key("left")
      elseif scene.index<A.team[count+1]-1 then key("right")
      elseif scene.index>A.team[count+1]-1 then key("left")
      else key("z") end
      return
    end
    if ui.tick==last then P.tick() return end
    last=ui.tick
    local event=scene.hud and scene.hud.event
    if scene.runners and scene.runners[1] and scene.runners[1].hurdles then jump(scene)
    elseif event and scene.phase then
      if seen~=scene then seen,mine=scene,{ui=wrap(ui),play=hand(event,A.load),n=0} end
      mine.n=mine.n+1
      if mine.n==600 then P.shot("event_"..event) end
      mine.play(mine.ui,scene,mine.n)
      local u=mine.ui
      if rawget(u,"touching") and rawget(u,"finger") then finger(u.finger()) else finger() end
    else
      finger()
      if ui.tick%15==0 then P.tap("z") return end
    end
    P.tick()
  end
  function A.screen()
    local ui=game.menu
    if not (ui and ui.flow and ui.box and ui.scene) then return false end
    local n=0
    while game.menu==ui do
      n=n+1
      assert(n<90000,"The course never ends")
      turn(ui)
    end
    finger()
    return true
  end
  return A
end
