-- ROM-free regression tests for HeartGold parity fixes found against melonDS:
-- 1. Opening the naming screen clears queued/held input (prevents stray 'A').
-- 2. Dimmed lower action button keeps CHECK instead of TALK during cutscenes.
-- 3. From a standstill, pressing a new direction turns in place before walking.
local T = require("tests.harness").suite("HeartGold parity input fixes")
local originalLove = love
love = love or require("tests.love_stub")

local Actors = require("src.core.game4.Actors")
local FieldMenu = require("src.core.game4.FieldMenu")
local Game4 = require("src.core.Game4")
local Input = require("src.core.Input")
local Intro = require("src.core.game4.field.Intro")
local Title = require("src.core.game4.Title")

-- 1. Naming screen clears buffered A/z press when Oak auto-opens naming on id==40.
do
  Input:init(true)
  local game = Game4.new()
  game.audio = { play = function() end, cry = function() end, advance = function() end, update = function() end }
  game.scene = { update = function() end, lifting = function() return false end }
  game.hud = { font = { wrap = function(_, s) return { s } end } }
  game.dialogue = {
    message = function(_, bank, id, name, layout)
      if bank == 254 then return "ETHAN" end
      return (name or (bank .. ":" .. tostring(id)))
        .. (layout and bank == 219 and id ~= 37 and id ~= 40 and "\r" or "")
    end,
  }
  game.effect = function() end
  game.newGame = function() end

  local title = setmetatable({ mode = "title", index = 1, trainer = 1, since = 0 }, Title)
  game.title = title
  title.intro = Intro.new(game, title)
  title.intro:askName(Actors.male)
  T.eq(title.intro.id, 40, "at Oak name prompt")

  -- Advance until one tick before unattended opens naming (idle lasts 40 field ticks = 40/30s).
  while not game.namingScreen do
    -- Queue a fresh z/a press right on every frame, as if tapping through Oak's text.
    game:keypressed("z")
    game:keyreleased("z")
    game:step(1 / 60)
  end

  local screen = assert(game.namingScreen, "naming screen opened")
  T.eq(#screen.name, 0, "leftover A/z press on opening frame does not type 'A'")
  T.eq(game.buffer, nil, "opening naming screen clears game.buffer")

  -- Subsequent fresh z press types 'A' normally.
  game:keypressed("z")
  game:keyreleased("z")
  game:step(1 / 60)
  for _=1,4 do game:step(1 / 60) end
  T.check(game.namingScreen == screen, "idle Oak prompt keeps the active keyboard open")
  T.eq(table.concat(screen.name), "A", "fresh z press inside naming screen types 'A'")
end

-- 2. Dimmed bottom-right action button keeps CHECK during cutscenes even facing an NPC.
do
  local drawnConfirm
  local fakeMenu = {
    lower = nil, mask = nil, icons = {}, dim = false,
    check = "CHECK", talk = "TALK", nextLabel = "NEXT", rod = "ROD",
    draw = function(self) drawnConfirm = self.confirm end,
  }
  local player = { map = 60, x = 695, z = 397, dir = "down" }
  local npc = { x = 695, z = 398, script = 2 }
  local game = {
    player = player,
    world = {
      tile = function() return 0 end,
      objects = function() return { npc } end,
    },
    events = { thread = true },
    lowerMenu = fakeMenu,
    hud = { yesNo = function() end },
    dialogue = { message = function(_, _, id) return id == 18 and "CHECK" or "TALK" end },
  }
  fakeMenu.lower = player
  fakeMenu.mask = 0

  FieldMenu.drawLower(game)
  T.check(fakeMenu.dim, "lower menu is dimmed during cutscene")
  T.eq(drawnConfirm, "CHECK", "cutscene keeps CHECK instead of TALK even facing an NPC")

  game.events.thread = nil
  FieldMenu.drawLower(game)
  T.check(not fakeMenu.dim, "lower menu is active when roaming")
  T.eq(drawnConfirm, "TALK", "roaming shows TALK when facing an NPC")
end

-- 3. Standstill directional tap in a new direction turns in place before walking.
do
  local game = Game4.new()
  game.time = 10
  game.player = { map = 64, x = 6, z = 6, dir = "down", settings = { 0, 0, 0, 0, 0, 0 } }
  game.events = {}
  game.scene = { lifting = function() return false end }
  local walked = {}
  game.walk = function(_, dir) walked[#walked + 1] = dir end

  -- First press from standstill turns left in place.
  game:action("left")
  T.eq(game.player.dir, "left", "first sideways tap turns player left")
  T.eq(#walked, 0, "first sideways tap from standstill does not walk")
  T.check((game.turnGrace or 0) > game.time, "turn sets turnGrace")

  -- Second press in the same direction steps immediately.
  game:action("left")
  T.eq(#walked, 1, "second press walks left")
  T.eq(walked[1], "left", "walks in the facing direction")

  -- Turning while already walking (fresh matTime) steps immediately.
  game.matTime = game.time
  game:action("up")
  T.eq(#walked, 2, "turning mid-walk steps immediately")
  T.eq(walked[2], "up", "walks up immediately")

  -- Turning toward a follower from standstill also turns in place with follower grace.
  game.matTime = nil
  game.follower = { x = 6, z = 5 }
  game.player.dir = "left"
  game:action("up")
  T.eq(game.player.dir, "up", "turns toward follower")
  T.eq(#walked, 2, "does not walk into follower on first tap")
  T.check(game.turnGrace >= game.time + 0.11, "uses follower turn grace")
end

love = originalLove
T.finish()
