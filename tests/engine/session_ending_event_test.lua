package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")

local T = require("tests.harness")
local check, eq = T.check, T.eq

local Runtime = require("src.mods.Runtime")
local SessionLifecycle = require("src.core.SessionLifecycle")

local savedWants, savedEmit = Runtime.wants, Runtime.emit

do
  local emitted = {}
  Runtime.wants = function(name) return name == "session.ending" end
  Runtime.emit = function(name, payload)
    emitted[#emitted + 1] = { name = name, payload = payload }
  end
  local order = {}
  local game = { reset = function() order[#order + 1] = "reset" end }
  local wrapped = Runtime.emit
  Runtime.emit = function(name, payload)
    order[#order + 1] = name
    wrapped(name, payload)
  end

  SessionLifecycle.endGameSession(game)

  local hit
  for _, e in ipairs(emitted) do
    if e.name == "session.ending" then hit = e end
  end
  check(hit ~= nil, "endGameSession emits session.ending to subscribed mods")
  check(hit and hit.payload and hit.payload.game == game,
    "session.ending carries the ending game")
  eq(order[1], "session.ending", "session.ending fires before game:reset")
  eq(order[2], "reset", "game:reset runs after session.ending")
end

do
  local emitted = 0
  Runtime.wants = function() return false end
  Runtime.emit = function() emitted = emitted + 1 end
  SessionLifecycle.endGameSession({ reset = function() end })
  eq(emitted, 0, "session.ending is not emitted when no mod subscribes")
end

Runtime.wants, Runtime.emit = savedWants, savedEmit

T.finish("session_ending_event_test")
