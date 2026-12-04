package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local eq = T.eq

local Boot = dofile("src/update/Boot.lua")

local PAYLOAD = "gen1recomp-9.9.9.love"
local REL = "updates/" .. PAYLOAD
local files = {}

local fs = {
  isFused = function() return true end,
  read = function(p)
    if p == "__pokeport_probe/src/core/Version.lua" then
      return "return { engine = '9.9.9', minShell = 1, payloadHost = 'love' }"
    end
    return files[p]
  end,
  write = function(p, s) files[p] = s return true end,
  append = function(p, s) files[p] = (files[p] or "") .. s return true end,
  remove = function(p) local had = files[p] ~= nil files[p] = nil return had end,
  getInfo = function(p)
    if p == "updates" then return { type = "directory" } end
    if files[p] then return { type = "file" } end
    return nil
  end,
  getDirectoryItems = function()
    local out = {}
    for k in pairs(files) do
      local name = k:match("^updates/([^/]+)$")
      if name then out[#out + 1] = name end
    end
    table.sort(out)
    return out
  end,
  createDirectory = function() return true end,
  mount = function() return true end,
  unmount = function() return true end,
  load = function()
    return function() love.load = function() end end
  end,
}

local function boot()
  package.loaded["src.core.Version"] = {
    engine = "1.0.0", shell = 3, payloadHost = "love",
    isDev = function() return false end,
  }
  _G.POKEPORT_PAYLOAD_MOUNTED = nil
  _G.love = { filesystem = fs }
  return Boot.run({})
end

local function reset(seed)
  for k in pairs(files) do files[k] = nil end
  for k, v in pairs(seed) do files[k] = v end
end

reset({ [REL] = "payload" })
eq(boot(), true, "control: a clean updates/ chainloads the payload")
eq(files[REL] ~= nil, true, "control: payload kept")

reset({ [REL] = "payload", ["updates/pending.txt"] = PAYLOAD })
eq(boot(), true, "one interrupted handoff still chainloads the payload")
eq(files[REL] ~= nil, true, "one interrupted handoff keeps the payload")
eq(files[REL .. ".strike"], nil, "a completed handoff clears the strike")
eq(files["updates/pending.txt"], nil, "a completed handoff clears pending.txt")

reset({ [REL] = "payload", ["updates/pending.txt"] = PAYLOAD,
  [REL .. ".strike"] = "1" })
eq(boot(), false, "a second interrupted handoff in a row falls back to bundled")
eq(files[REL], nil, "a second interrupted handoff in a row deletes the payload")
eq(files[REL .. ".strike"], nil, "the strike goes with the payload")

T.finish("update_crash_guard_strike")
