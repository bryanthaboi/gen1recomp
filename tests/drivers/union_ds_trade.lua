local U = require("tests.drivers.util")
local D = require("tests.support.union_trade_driver")
local FakeRelay = require("tests.support.fake_relay")
local GameVersion = require("src.core.GameVersion")
local Protocol2 = require("src.online.Protocol2")

local HOST = {}

HOST.heartgold = {
  start = function(game)
    local p = require("src.core.game4.Profile").new(0, "Ethan")
    p.starter, p.spawn = 155, 7
    p.map, p.x, p.z, p.dir = 2, 8, 8, "down"
    p.dynamicWarp = { map = 69, warp = 0, x = 7, z = 2, dir = "down" }
    p.party = { { species = 16, level = 20, moves = { 33 } }, { species = 155, level = 20, moves = { 33, 43 }, isStarter = true } }
    p.dex, p.bag, p.gear, p.trainerCard, p.canSave, p.optionsButton = true, true, true, true, true, true
    require("src.core.game4.battle.Roster").prepare(game.cart, p)
    game.title, game.player = nil, p
    game.world:setPlayer(p)
    game:place()
  end,
  mine = function(p) return p.party[1].species end,
  reload = function(game)
    local p = game:openSlot()
    return p, p and { p.map, p.x, p.z }, { 69, 7, 2 }, game.refused
  end,
  inside = function(game) return game.player.map == 2 and game.player.x == 8 end,
}

HOST.black = {
  start = function(game)
    local p = require("src.core.game5.Profile").new(require("src.core.GameVersion").get())
    p.name, p.stage, p.starter, p.postgame = "Hilbert", 65, 495, true
    p.map, p.x, p.y, p.dir = "zone:422", 9, 12, "up"
    p.unionReturn = { map = "zone:41", x = 4, y = 5, dir = "down" }
    p.party = {}
    for i, id in ipairs({ 16, 495 }) do p.party[i] = game.battle:mon(id, 20) end
    game.player, game.continue = p, nil
    game:scene("field")
  end,
  mine = function(p) return p.party[1].id end,
  reload = function(game)
    local p, _, _, refused = require("src.core.game5.Persistence").read(game)
    return p, p and { p.map, p.x, p.y }, { "zone:41", 4, 5 }, refused
  end,
  inside = function(game) return game.player.map == "zone:422" and game.player.x == 9 end,
}
HOST.soulsilver, HOST.white = HOST.heartgold, HOST.black

return function(game)
  local host = assert(HOST[GameVersion.get()])
  U.wait(30)
  local seat = FakeRelay.new({ clock = function() return love.timer.getTime() end }):seat("00000001", "ETHAN")
  local Client = require("src.online.Client")
  Client.reset()
  Client.configure({ relayAddress = "fake:3", connect = function() return seat.transport end })
  Protocol2.XGEN = 2
  host.start(game)
  U.wait(60)
  return D.run(game, { peerVersion = "crystal", expectReceived = 76,
    peerGame = function() return D.peerGame("crystal", 75, 30, { 33, 111 }) end,
    mine = function() return host.mine(game.player) end,
    after = function(ok)
      ok(host.inside(game), "the player still stands in the room")
      local p, at, want, refused = host.reload(game)
      ok(p ~= nil and not refused, "the save opens again " .. tostring(refused or ""))
      if not p then return end
      ok(host.mine(p) == 76, "the reloaded party has the evolved Golem")
      ok(#p.party == 2, "and nobody else went missing")
      ok(at[1] == want[1] and at[2] == want[2] and at[3] == want[3],
        "it starts at the door the player came from: " .. table.concat(at, ","))
    end })
end
