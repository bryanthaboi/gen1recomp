-- The GTS of the Global Terminal. Its steps are those of game4/gts; the
-- screens are archive a/0/9/6 and the text is bank 208.
local Cargo = require("src.online.global.Cargo")
local Flow = require("src.core.game4.Flow")
local Gts = require("src.online.global.Gts")
local Input = require("src.core.Input")
local Kit = require("src.core.game4.dex.Kit")
local Link = require("src.core.game5.global.Link")
local Shared = require("src.core.game4.gts.App")
local App = {}
for name, method in pairs(Shared) do App[name] = method end
for _, part in ipairs({ "Draw", "Room", "Pick", "Film" }) do
  for name, method in pairs(require("src.core.game5.gts." .. part)) do App[name] = method end
end
App.__index = App

App.archive = "a/0/9/6"
local MUSIC, BANK = 1158, 208
local KEYS = { "a", "b", "up", "down", "left", "right", "select", "l", "r" }
local NAMED = { a = "z", b = "x" }

App.answers = { 184, 256, 88, 136 }
App.sounds = { select = 1352, page = 1352, refuse = 1370, login = 1372, logoff = 1373, arrive = 1356, leave = 1361 }

local LINES = { [28] = 41, [68] = 74, [109] = 115, [159] = 134, [155] = 168, [173] = 130, [177] = 26, [178] = 26,
  [179] = 26, [234] = 45, [235] = 46, [236] = 47, [237] = 48, [238] = 115 }

local function clean(text) return (text:gsub("{b%x%x%x:%d+}", ""):gsub("[\r\n\f ]+$", "")) end

local function fill(text, values)
  return (text:gsub("{%x+:(%d+)}", function(slot) return tostring(values and values[tonumber(slot) + 1] or "") end))
end

-- id is that of HeartGold's bank 775.
function App:text(id, values)
  local text = self.game.text
  if id >= 188 and id <= 213 then
    local at = id - 188
    return (text:get(BANK, 116 + math.floor(at / 3)):sub(at % 3 + 1, at % 3 + 1))
  elseif id == 180 then return text:get(158, 13) end
  return fill(clean(text:get(BANK, LINES[id] or id > 26 and id + 6 or id)), values)
end

function App:line(bank, id, values) return fill(clean(self.game.text:get(bank, id)), values) end
function App:species(id) return self.game.text:get(70, id) end
function App:item(id) return id and id > 0 and self.game.text:get(54, id) or "" end
function App:called(mon) return mon.nickname or self:species(mon.species or mon.id) end
function App:effect(name) self.audio:effect(self.sounds[name]) end
function App:ratio(species) return self.game.battle.data:personal(species).genderRatio end
function App:evolvedText(out) return self:line(172, 2, { self:called(out.came), self:species(out.evolved) }) end
function App:returnedText(out) return self:line(10, 29, { self:called(out.mon) }) end

function App:chooseLevel() return Shared.chooseLevel(self, true) end

function App:ofLetter(letter)
  if not self.letters then
    self.letters = {}
    for i = 0, 25 do self.letters[i] = {} end
    local p = self.player
    for id = 1, 649 do
      local key = tostring(id)
      if p.seen[key] or p.caught[key] then
        local list = self.letters[self:species(id):byte() - 65]
        if list then list[#list + 1] = id end
      end
    end
    for _, list in pairs(self.letters) do
      table.sort(list, function(a, b) return self:species(a) < self:species(b) end)
    end
  end
  return self.letters[letter]
end

-- kind is App or something made of it.
function App.open(game, kind)
  kind = kind or App
  local self = setmetatable({ game = game, cart = game.cart, player = game.player, audio = game.audio,
    time = 0, tick = 0, dark = 16, high = 16, view = 2 }, kind)
  local faces = self:faces()
  self.kit = Kit.new(game.cart, { text = game.text, normal = faces.normal, bold = faces.normal }, App.archive, App.sets)
  self.kit.print = App.printed
  self.cargo = Cargo.new(5, game)
  self.gts = Gts.new(Link.terminal(game), self.cargo)
  if self.prepare then self:prepare() end
  self.room = { y = -20, anim = 0, people = {} }
  local Scenes = require("src.core.game5.Scenes")
  if not kind.nested then Scenes.cover(game, "field", 16) end
  game.global, game.mode = self, "global"
  if not kind.quiet then game:music(MUSIC) end
  self:run(function() self:main() end)
  coroutine.yield()
  if not kind.nested then Scenes.reveal(game, 16) end
  return self.outcome
end

function App:close()
  local game = self.game
  self.closed, self.leaving = true, true
  game.global = nil
  if not self.quiet then game:music(require("src.core.game5.Story").fieldMusic(game)) end
end

function App:step(dt)
  for _, key in ipairs(KEYS) do
    if Input:wasPressed(key) then
      self:keypressed(NAMED[key] or key)
      break
    end
  end
  Flow.update(self, dt)
  if self.leaving then
    self.leaving = nil
    self.game:resume()
  end
end

function App:pointer(x, y, upper)
  if upper and self:dual() then return end
  self:mousepressed(2 * x, 2 * y, 1)
end

return App
