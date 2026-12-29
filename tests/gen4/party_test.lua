-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/party_test.lua
local Party = require("src.core.game4.Party")
local S = require("tests.harness").suite("HeartGold field party")

local exits = 0
local function close() exits = exits + 1 end
local party = Party.new({}, {}, close)
party:mousepressed(80, 40, 1)
S.eq(party.cursor, 2, "empty party only offers Cancel")
S.eq(exits, 0, "empty slot is inert")
party:keypressed("z")
S.eq(exits, 1, "cancel closes empty party")

-- Exercise input and nested-page transitions without the ROM or GPU.
party.details.mon, party.cursor = {}, 1
party:mousepressed(300, 60, 1)
S.eq(party.details.page, "party", "empty reserve slots are inert")
party:mousepressed(80, 40, 1)
S.eq(party.choice, 1, "Summary is the first partner action")
party:mousepressed(370, 135, 1)
S.check(party.switching, "Switch opens destination selection")
party:keypressed("x")
S.check(not party.switching, "Switch can be canceled with a single partner")
party:keypressed("z")
party:mousepressed(350,200,1)
S.eq(#party.buttons, 3, "Item offers Give, Take, Quit")
party:keypressed("down")
party:keypressed("z")
S.eq(party.notice, 82, "Take reports no held item")
party:mousepressed(250,320,1)
S.check(not party.notice, "tap clears message")
party:keypressed("z")
party:mousepressed(455,340,1)
S.check(not party.buttons, "Quit returns to roster")
party:keypressed("down")
S.eq(party.cursor, 2, "select Cancel")
party:mousepressed(456, 352, 1)
S.eq(exits, 2, "tap Cancel closes roster")

-- src/party_menu.c:158
do
  local p = Party.new({}, {}, close)
  for i = 1, 6 do p.mons[i] = {hp=1} end
  p.cursor, p.first = 1, 1
  local function path(keys)
    local out = {}
    for key in keys:gmatch("%a+") do p:keypressed(key); out[#out+1] = p.cursor end
    return table.concat(out, " ")
  end
  S.eq(path("right right right right right right right"), "2 3 4 5 6 7 1", "Right goes through everyone")
  S.eq(path("left left left left left left left"), "7 6 5 4 3 2 1", "Left goes back the same way")
  S.eq(path("right down down down up"), "2 4 6 7 5", "Up from Cancel returns to the column of the first")
  p.mons[5], p.mons[6], p.cursor = nil, nil, 3
  S.eq(path("down up down down"), "5 3 5 2", "empty places are passed over")
end

local rom = os.getenv("HEARTGOLD_ROM")
if rom and rom ~= "" then
  local file = assert(io.open(rom, "rb"))
  local cart = require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  local original = love
  local function noop() end
  love = {
    image = {newImageData = function(w,h,fmt,bytes)
      if bytes then assert(#bytes == w*h*4) end
      return {bytes=bytes, setPixel=noop, setFilter=noop, release=noop}
    end},
    graphics = {
      draw=function(image) assert(image) end, rectangle=noop,
      getColor=function() return 1,1,1,1 end, setColor=noop,
      newImage=function(data) return data end, newQuad=function(...) return {...} end,
    },
  }
  local Screens = require("tests.gen4.support.screens")
  for _, species in ipairs({152,155,158}) do
    local player = {starter=species,level=5,hp=10,map=60,flags={},sprite=0,name="ETHAN",trainerId=1}
    require("src.core.game4.battle.Roster").prepare(cart,player)
    player.party[2] = {species=16,level=3,moves={33}}
    local p = Party.new(cart, player, close)
    p:draw()
    S.check(p.panels[1].bytes ~= p.panels[2].bytes, "selected palette for " .. species)
    p:update(0.3)
    local said
    p.ui.prompt.draw = function(_, text, _, _, ink) said = {text, ink} end
    p.buttons, p.choice = {}, 1
    p:draw()
    S.check(said[1]:match("^Do what with\n.+%?$"), "the line breaks of the cartridge")
    local ink = require("src.core.game4.battle.Widgets").colors(cart, "a/0/1/6", 8)
    S.eq(said[2].color[3], ink[1][3], "the colors of LoadFontPal1")
    p.buttons, p.ui.prompt.draw = nil, nil
    p:keypressed("down")
    p:draw()
    p:keypressed("up")
    p:keypressed("z")
    p:draw()
    p:keypressed("down")
    p:keypressed("down")
    p:keypressed("z")
    p:draw()
    p:keypressed("down")
    p:keypressed("z")
    p:draw()
    p:keypressed("x")
    p.game = {screen=noop}
    local before = love
    love = Screens.love()
    p:mousepressed(80,40,1)
    p:mousepressed(384,80,1)
    S.check(p.summary, "tap Summary for " .. species)
    Screens.run(p, 40)
    p:draw()
    p:keypressed("down")
    Screens.run(p, 40)
    p:keypressed("x")
    Screens.run(p, 60)
    S.check(not p.summary, "back to the party")
    S.eq(p.cursor, 2, "on the one that was shown last")
    love = before
  end
  love = original
end
S.finish()
