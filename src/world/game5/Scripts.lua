local Inventory = require("src.core.game5.Inventory")
local Lifecycle = require("src.core.game5.Lifecycle")
local Members = require("src.core.game5.script.Members")
local Menu = require("src.core.game5.menu.Services")
local Records = require("src.world.game5.Records")
local Scenes = require("src.core.game5.Scenes")
local Script = require("src.core.game5.script.Script")
local S = { moneyCap = 9999999, refused = { take_coins = "Black and White keep no coins" } }

local offsets = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }
local function story() return require("src.core.game5.Story") end

local function settle(game, walk)
  game.field:clearAnimation()
  if walk.object then
    require("src.world.game5.WorldAPI").world.place(game, walk.object, walk.x, walk.y, walk.dir)
  end
end

function S.running(game, token) return game.script ~= nil and game.modScript == token end

function S.play(game, token, _, body, finished)
  local state = {}
  game.modScript, game.modState = token, state
  game.beside = function(dt)
    local walk = state.walk
    if walk and game.field:animate(game.player, walk.scene, dt) then
      state.walk = nil
      settle(game, walk)
    end
    return state.reader and state.reader()
  end
  game.afterEvent = function()
    game.modScript, game.modState, game.beside, game.blackHold = nil, nil, nil, nil
    finished()
  end
  game:event(body)
end
function S.whiteOut() end
function S.lose(game)
  local before = Script.snapshot(game.player)
  local ok, problem, moved = pcall(story().blackout, game)
  if ok and problem then return true end
  if ok then problem = moved end
  Script.restore(game.player, before)
  if game.scriptError ~= problem then game:say(tostring(problem)) end
  return true
end

function S.wait(game, frames)
  local finish = game.time + frames / 60
  while game.time + 1e-8 < finish do Scenes.timed(game, "wipe", finish - game.time) end
end
function S.join(game)
  while game.modState.walk do S.wait(game, 1) end
end

local function sing(game, opts)
  if opts.cry then game.audio:cry(opts.cry) end
  if opts.sound then S.playSound(game, opts.sound) end
end
local function singing(game, opts)
  local audio = game.audio
  return opts.cry and audio:cryPlaying() or opts.sound and (audio:fanfarePlaying() or audio:effectPlaying(opts.sound))
end
local function engage(game, opts)
  if opts.engage then S.playMusic(game, opts.engage) end
end
function S.text(game, text, opts)
  local state = game.modState
  text = text:gsub("\v", "\n")
  if opts.ask then
    sing(game, opts)
    engage(game, opts)
    local head, last = text:match("^(.*)\f([^\f]*)$")
    if head then game:say(head) end
    return game:ask(last or text) and true or false
  end
  if opts.cry or opts.sound or opts.engage or opts.auto then
    local lines = game.font:wrap(text:match("[^\f]*$"), 232)
    local first, second = lines[math.max(1, #lines - 1)], #lines > 1 and lines[#lines] or nil
    local started, engaged = false, false
    state.reader = function()
      if game.mode ~= "dialogue" or game.page[1] ~= first or game.page[2] ~= second
          or game.printTime * game.printRate < game.pageLength then return end
      if not started then
        started = true
        return sing(game, opts)
      end
      if singing(game, opts) then return end
      if not engaged then
        engaged = true
        engage(game, opts)
      end
      if opts.auto or opts.cry and not opts.cryWait then
        state.reader = nil
        game:resume()
        return true
      end
    end
    game:say(text)
    state.reader = nil
    if not started then sing(game, opts) end
    if not engaged then
      while singing(game, opts) do S.wait(game, 1) end
      engage(game, opts)
    end
    return
  end
  game:say(text)
end
function S.choose(game, labels, default) return Menu.choose(game, "", labels, default) end

function S.mart(_, id) return id == 0 end
function S.openMart(game) Menu.shop(game) end

function S.escape(game, map, x, y)
  local zone = game.field:zone(map)
  for i = 0, zone.warpCount - 1 do
    local warp = zone.warps[i]
    if not warp.rail and x >= warp.x and x < warp.x + math.max(1, warp.width)
        and y >= warp.y and y < warp.y + math.max(1, warp.height) then
      return { zone = zone.id, anchor = i }
    end
  end
end
function S.remember(game, at) game.player.services.escape = at end

function S.warp(game, map, x, y, dir)
  game.scriptError = nil
  story().warp(game, { map = map, x = x, y = y, dir = dir, swift = game.blackHold ~= nil })
  return game.scriptError == nil
end
function S.fade(game, out, white)
  if out then
    if game.blackHold then return end
    Scenes.cover(game, "field", 12, white)
    game.blackHold = white and "white" or true
  elseif game.blackHold then
    game.blackHold = nil
    Scenes.reveal(game, 12, white)
    S.wait(game, 12)
  end
end

local function fight(game, kind, options)
  game.blackHold = nil
  local result = game:fight(kind, options)
  if result == "none" then error("no battle could start", 0) end
  return result
end
function S.lastResult(game) return game.battle.result end
function S.wild(game, species, level) return fight(game, "wild", { species = species, level = level }) end
function S.trainer(game, id)
  return id <= 615 and (pcall(game.battle.data.trainer, game.battle.data, id))
end
function S.fight(game, id) return fight(game, "trainer", { trainerId = id }) end

function S.options(game) return game.host end
function S.savable(game)
  return require("src.core.game5.Profile").valid(game.player, game.field, game.battle)
end
S.setFlag = Lifecycle.setFlag

function S.item(game, id) return Records.number(game, "item", id) end
function S.itemId(game, number) return Records.name(game, "item", number) end
function S.count(game, id) return Inventory.count(game.player, id) or 0 end
function S.addItem(game, id, n) return Inventory.add(game.player, id, n) end
function S.removeItem(game, id, n) return Inventory.remove(game.player, id, n) end

function S.heal(game) game.battle:heal(game.player) end
function S.see(game, species) require("src.core.game5.Party").sight(game.player, { id = species }) end

function S.give(game, gift)
  local mon = game.battle:mon(gift.species, gift.level)
  mon.nickname = gift.nickname
  local ok, box = require("src.core.game5.Storage").receive(game.player, mon)
  if ok then return mon, box > 0 and box or nil end
end
function S.nickname(game, mon) return story().nickname(game, mon) end

function S.words(game, kind, about)
  local text = game.text
  local line, slots
  local species = about.species and game.battle:name(about.species)
  if kind == "item" then
    local n, id = about.count, about.item
    local key = n == 1 and Inventory.info(game.cart, id).pocket == 4
    line = text:get(283, n > 1 and 3 or key and 1 or 0, true)
    slots = { [0] = game.player.name, key and text:get(54, id) or text:get(n > 1 and 280 or 279, id), n }
  elseif kind == "full" then
    line, slots = text:get(283, 8, true), { [0] = text:get(280, about.item) }
  elseif kind == "nickname" then
    line, slots = text:get(285, 8, true), { [0] = species }
  else
    line, slots = text:get(234, 176), { [0] = about.nickname or species, text:get(9, 5 + about.box) }
  end
  line = line:gsub("{ff00:%d+}", ""):gsub("{be01:%d+}", "\f"):gsub("{be00:%d+}", "\n")
  return (line:gsub("{01%x%x:(%d+)}", function(n) return (tostring(slots[tonumber(n)]):gsub("{.-}", "")) end))
end

function S.node(game, who)
  local at = who == "player" and game.player or who
  if at.rail then error("path actors can't be moved", 0) end
  return { x = at.x, y = at.y }
end
function S.step(game, node, dir)
  local N, d = require("src.world.game5.WorldAPI").world, offsets[dir]
  if not N.canStep(game, node, dir) then return end
  return { x = node.x + d[1], y = node.y + d[2] }
end
function S.move(game, who, dirs, wait)
  S.join(game)
  local id, commands = who == "player" and 255 or who.id, {}
  local walk = S.node(game, who)
  for _, dir in ipairs(dirs) do
    local last = commands[#commands]
    if last and last.dir == dir then last.walk = last.walk + 1
    else commands[#commands + 1] = { id = id, walk = 1, dir = dir } end
    walk.x, walk.y, walk.dir = walk.x + offsets[dir][1], walk.y + offsets[dir][2], dir
  end
  walk.object = who ~= "player" and who or nil
  walk.scene = { script = true, commands = commands }
  if not wait then
    game.modState.walk = walk
    game.field:animate(game.player, walk.scene, 0)
    return
  end
  Scenes.field(game, walk.scene)
  settle(game, walk)
end

S.emotes = { shock = 50, question = 51 }
function S.emote(game, who, icon, frames)
  Scenes.field(game, { script = true, commands = { { id = who == "player" and 255 or who.id, emote = icon, frames = frames } } })
  game.field:clearAnimation()
end

function S.sound(game, id, kind)
  if type(id) ~= "number" then return false end
  local profile = game.audio.profile
  if kind == "music" then return id >= 1000 and id <= profile.lastSong end
  return id >= profile.firstJingle and id <= profile.lastJingle
    or id >= profile.firstEffect and id <= profile.lastEffect
end
local function jingle(game, id)
  return id >= game.audio.profile.firstJingle and id <= game.audio.profile.lastJingle
end
function S.playSound(game, id)
  if jingle(game, id) then return game.audio:fanfare(id) end
  game.modState.effect = id
  game.audio:effect(id)
end
function S.playJingle(game, id)
  S.playSound(game, id)
  while S.sounding(game) do S.wait(game, 1) end
end
function S.sounding(game)
  local id = game.modState.effect
  return game.audio:fanfarePlaying() or id and game.audio:effectPlaying(id)
end
function S.playMusic(game, id)
  game.keptMusic = { map = game.player.map, track = id }
  game:music(id)
end
function S.stopMusic(game) S.playMusic(game, nil) end
function S.mapMusic(game)
  game.keptMusic, game.track = nil, nil
  game:music(story().fieldMusic(game))
end

function S.offer(game, id) return Members.offers(game, id) end
function S.trade(game, id) return Members.exchange(game, id) end

return S
