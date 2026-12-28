-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/starter_test.lua
local Starter = require("src.core.game4.Starter")
local S = require("tests.harness").suite("HeartGold starter selector")
local view = Starter.new()
local state = {choice=1}
S.eq(view:hit(128, 100, state), "z", "inspect the front ball")
S.eq(view:hit(80, 32, state), 2, "left ball is Cyndaquil")
S.eq(view:hit(176, 32, state), 3, "right ball is Totodile")
S.eq(view:hit(74,38,{choice=1,dualScreen=true}),2,"dual-screen left ball")
S.eq(view:hit(182,38,{choice=1,dualScreen=true}),3,"dual-screen right ball")
S.eq(view:hit(128, 169, state), nil, "message does not choose")
state.choice, state.inspectChoice = 2, true
S.eq(view:hit(180, 63, state), "z", "front ball moves to the right pane")
S.eq(view:hit(148, 18, state), 3, "left ball after turn")
S.eq(view:hit(212, 18, state), 1, "right ball after turn")
S.eq(view:hit(52, 52, state), nil, "preview is not a ball")
state.confirmChoice = true
S.eq(view:hit(180, 53, state), "z", "accept by pressing the button")
S.eq(view:hit(206, 53, state), "x", "decline outside button")
S.eq(view:hit(256, 96, state), nil, "ignore letterboxing")

local rom = os.getenv("HEARTGOLD_ROM")
if rom then
  local f = assert(io.open(rom, "rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local previous = love
  local vertices, draws = 0, 0
  local function skip() end
  local function image(w, h, _, pixels)
    if pixels then assert(#pixels == 4*w*h) end
    return {setFilter=skip, setWrap=skip, release=skip, setPixel=skip}
  end
  love = {image={newImageData=image}, graphics={
    newImage=function(data) return data end,
    newMesh=function(_, v)
      vertices = vertices + #v
      return {setTexture=skip}
    end,
    newShader=function() return {send=skip} end,
    newQuad=function() return {} end,
    draw=function(drawable) if drawable.setTexture then draws = draws+1 end end,
    setColor=skip, getColor=function() return 1,1,1,1 end, rectangle=skip,
    clear=skip, setDepthMode=skip, setShader=skip, push=skip, pop=skip,
  }}
  local font = require("src.core.game4.Font").new(cart)
  local game = {
    dialogue=require("src.core.game4.Dialogue").new(cart),
    hud=require("src.core.game4.Hud").new(cart, font),
    time=0, choice=1,
  }
  view = Starter.new(cart)
  view:draw(game)
  local machine = view.machine
  S.eq(#machine.tabletop, 2, "vertex-colored tabletop")
  S.eq(#machine.turntable, 10, "turntable materials")
  S.eq(#machine.ball, 6, "complete ball including hinged shell")
  S.check(machine.ball.highlight, "camera-facing highlight")
  S.eq(#machine.rocks, 160, "rocking frames")
  S.eq(#machine.lights, 104, "turntable light frames")
  S.eq(draws, 30, "three balls on one turntable")
  local initial = vertices
  for i = 1, 3 do
    game.choice, game.inspectChoice, game.confirmChoice = i, true, false
    view:draw(game)
    game.time = game.time + 0.25
    view:draw(game)
    game.confirmChoice = true
    view:draw(game)
    game.time = game.time + 0.25
    view:draw(game)
  end
  S.eq(vertices, initial, "reuses meshes across rotations and zooms")
  for id = 0, 8 do
    local width = id >= 7 and 232 or 216
    local lines = game.hud.font:wrap(view.messages[id], width)
    S.eq(#lines, id == 7 and 1 or 2, "fits message "..id)
    if id >= 1 and id <= 6 then
      S.check(lines[1]:find("%u%u+") and game.hud.font:width(lines[1]) <= 216,
        "colored name fits on first line "..id)
    end
  end
  love = previous
end
S.finish()
