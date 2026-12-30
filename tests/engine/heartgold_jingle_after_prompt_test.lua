package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
local eq = T.eq
local Script = require("src.core.game4.field.Script")
local Commands = require("src.core.game4.field.Commands")

local function order(text)
  local log = {}
  local game = {
    player = { vars = {}, flags = {} },
    dialogue = { message = function() return text end },
    audio = { fanfare = function(_, id) log[#log + 1] = "jingle " .. id end },
  }
  local s = Script.new(game)
  local co = coroutine.create(function()
    Commands.run(s, 45, 1, 0)
    Commands.run(s, 78, 1, 1186)
    s:flush()
  end)
  while coroutine.status(co) ~= "dead" do
    local ok, kind = coroutine.resume(co)
    assert(ok, kind)
    if kind then log[#log + 1] = kind end
  end
  return table.concat(log, ", ")
end

eq(order("I have something for you!\r"), "text, jingle 1186", "a page that waits for a button is read before the jingle")
eq(order("Turn the page.\f"), "text, jingle 1186", "so is one that waits to scroll")
eq(order("Obtained the Zephyr Badge!"), "jingle 1186, text", "a page with no prompt shows along with the jingle")

T.finish()
