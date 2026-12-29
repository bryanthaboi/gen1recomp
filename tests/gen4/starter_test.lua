-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/starter_test.lua
local Starter = require("src.core.game4.Starter")
local S = require("tests.harness").suite("HeartGold starter selector")
local log = {}
local function hearing(game)
  game.effect = function(_, id, pitch) log[#log+1] = pitch and id.."/"..pitch or id end
  game.audio = {cry=function(_, id) log[#log+1] = "cry "..id end}
  return game
end
local function heard(expected, label) S.eq(table.concat(log, " "), expected, label);log = {} end
local view = Starter.new()
local game = hearing({dualScreen=true, dialogue={message=function() return "ten signs." end}})
local function frames(n) for _ = 1, n do view:update(1/60) end end
local function key(k) view:action(k);frames(2) end
view:open(game)
frames(12)
S.check(view.state == "in", "six steps of the fade, 30 a second")
frames(4)
S.check(view.state == "print" and view.message == 0, "then the question is printed")
view:action("z")
frames(30)
S.check(view.state == "ready" and view.phase == "none", "keys do nothing until it is there")
key("x")
S.eq(view.phase, "none", "nothing to go back from")
key("z")
S.eq(view.phase, "inspect", "the ball in front")
heard("cry 152", "Chikorita")

-- src/choose_starter_app.c:970
key("left")
heard("1543/"..2^(-512/768), "the machine turns")
S.check(math.abs(view.rotation) < 1e-9, "it starts to turn on the next step")
frames(2)
S.check(math.abs(view.rotation+math.pi/16) < 1e-9, "one step in two frames")
frames(18)
S.check(view.state == "turn" and game.choice == 1, "ten steps are not enough")
frames(2)
S.check(view.state == "ready" and game.choice == 2, "left leads to Cyndaquil")
heard("cry 155", "its cry comes at the end of the turn")
local rock = view.rock
frames(20)
S.eq(view.rock, rock+10, "the ball rocks 30 times a second")

-- src/choose_starter_app.c:452
key("z")
frames(16)
S.check(view.zoom == 1 and view.tilt == 8 and view.state == "settle", "near in eight steps")
S.check(view.phase == "inspect", "not asked before the ball rocks less")
frames(140)
S.check(view.phase == "confirm" and view.message == 2 and view.state == "ready", "then the question")
key("left")
S.eq(game.choice, 2, "no turning now")
key("x")
S.check(not view.shown and view.phase == "none", "away from it, the Pokémon goes")
frames(60)
S.check(view.zoom == 0 and view.tilt == 0 and view.message == 0 and view.state == "ready", "and the first question comes back")

view:touch(74, 38)
frames(26)
S.eq(game.choice, 1, "left ball of Cyndaquil is Chikorita")
view:touch(74, 38)
frames(26)
S.eq(game.choice, 3, "left ball of Chikorita is Totodile")
view:touch(182, 38)
frames(26)
S.eq(game.choice, 1, "right ball of Totodile is Chikorita")
view:touch(128, 100)
frames(180)
S.eq(view.phase, "confirm", "the ball in front asks")
view:touch(200, 20)
frames(60)
S.eq(view.phase, "none", "beside the ball declines")
view:touch(256, 96)
frames(2)
S.eq(view.phase, "none", "ignore letterboxing")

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
  local game = hearing({
    dialogue=require("src.core.game4.Dialogue").new(cart),
    hud=require("src.core.game4.Hud").new(cart, font),
    player={party={}},
  })
  view = Starter.new(cart)
  view:open(game)
  view:draw(game)
  local machine = view.machine
  S.eq(#machine.tabletop, 2, "vertex-colored tabletop")
  S.eq(#machine.turntable, 10, "turntable materials")
  S.eq(#machine.ball, 6, "complete ball including hinged shell")
  S.check(machine.ball.highlight, "camera-facing highlight")
  S.eq(#machine.burst, 3, "light out of the ball")
  S.eq(machine.rocking.frames, 160, "rocking frames")
  S.eq(machine.opening.frames, 160, "opening frames")
  S.eq(#machine.lights, 104, "turntable light frames")
  S.eq(draws, 30, "three balls on one turntable")
  local initial = vertices
  for _ = 1, 200 do view:update(1/60) end
  for _, k in ipairs({"z", "right", "z"}) do
    view:action(k)
    for _ = 1, 260 do view:update(1/60) if _%20 == 0 then view:draw(game) end end
  end
  S.eq(view.phase.." "..game.choice, "confirm 3", "Totodile")
  log = {}
  view:action("z")
  view:update(1/30)
  heard("1514", "chosen")
  view:update(1/30)
  heard("1528", "the ball opens")
  -- src/choose_starter_app.c:462
  local ticks = 0
  while game.choice and ticks < 100 do view:update(1/30) if game.choice then view:draw(game) end ticks = ticks+1 end
  S.eq(ticks, 28, "both screens turn white")
  S.check(game.player.starter == 158 and game.player.party[1].species == 158 and not view.state, "and Totodile is there")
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
