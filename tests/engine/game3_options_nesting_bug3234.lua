-- #3234: the PokeNav map, wall map, wall clock, Berry Blender and starter
-- choice read the frame type through Options.block(session.options), which
-- nested the options one level deeper per call until options.lua was unreadable.
--   luajit tests/engine/game3_options_nesting_bug3234.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
love = love or require("tests.love_stub")

local GameVersion = require("src.core.GameVersion")
local Options = require("src.core.game3.options")
local SaveData = require("src.core.SaveData")
local SaveSerializer = require("src.core.SaveSerializer")
local RegionMap = require("src.core.game3.scripting.natives_region_map_rse")

local before = GameVersion.get()

local function memfs(files)
  return {
    files = files,
    write = function(path, content) files[path] = content return true end,
    read = function(path) return files[path] end,
    remove = function(path) files[path] = nil return true end,
    getInfo = function(path) return files[path] ~= nil and { type = "file" } or nil end,
  }
end

-- ---- drawing never nests

for _, id in ipairs({ "emerald", "ruby", "sapphire" }) do
  GameVersion.set(id)
  local engine = { voidFill = "trees", [id] = { textSpeed = 2, frameType = 7, buttonMode = 2, voidFill = "water" } }
  local session = { version = id }
  local block = Options.bind(session, engine)
  for _ = 1, 300 do
    eq(RegionMap.frameType(session), 7, id .. " map draws the chosen frame")
    Options.ensure(session)
  end
  eq(session.options, block, id .. " session keeps its block")
  eq(session.engineOptions, engine, id .. " session keeps the engine options")
  eq(block[id], nil, id .. " options are not nested")
  eq(Options.block(block), block, id .. " block of a block is itself")
  eq(engine.voidFill, "trees", id .. " root voidFill is untouched")
  eq(block.text_speed, 2, id .. " text_speed alias survives")
  eq(block.l_equals_a, true, id .. " l_equals_a alias survives")
end

-- ---- files that are already nested are repaired

-- what the old code left: the outer level refilled with defaults, stripped
-- levels below it, and the player's values at the bottom
local function damaged(levels)
  local root = SaveData.defaultOptions()
  root.videoMode = "borderless"
  root.mods = { foo = false }
  root.emerald = { textSpeed = 1, battleScene = 0, battleStyle = 0, sound = 0,
    buttonMode = 0, frameType = 0, voidFill = "water", eventTickets = 1 }
  local o = root.emerald
  for _ = 1, levels - 2 do
    o.emerald = { voidFill = "map" }
    o = o.emerald
  end
  o.emerald = { textSpeed = 2, battleScene = 1, battleStyle = 1, sound = 1,
    buttonMode = 2, frameType = 7, voidFill = "map" }
  return SaveSerializer.encode(root)
end

local function checkRepaired(opts, label)
  eq(opts.videoMode, "borderless", label .. ": video mode survives")
  eq(opts.mods.foo, false, label .. ": a disabled mod stays disabled")
  local e = opts.emerald
  check(type(e) == "table" and e.emerald == nil, label .. ": one emerald table")
  eq(e.textSpeed, 2, label .. ": text speed comes from the deepest level")
  eq(e.battleStyle, 1, label .. ": battle style comes from the deepest level")
  eq(e.frameType, 7, label .. ": frame comes from the deepest level")
  eq(e.voidFill, "water", label .. ": a changed outer value beats a deeper default")
  eq(e.eventTickets, 1, label .. ": a key only the outer level has survives")
end

for _, levels in ipairs({ 2, 100, 806 }) do
  local body = damaged(levels)
  local fs = memfs({ ["options.lua"] = body, ["options.lua.bak"] = body })
  eq(SaveSerializer.decode(body) == nil, levels > 127, levels .. " levels: plain reader result")
  local opts = SaveData.loadOptions(fs)
  checkRepaired(opts, levels .. " levels, loaded")
  check(SaveData.saveOptions(opts, fs) ~= nil, levels .. " levels: the repaired options save")
  for _, name in ipairs({ "options.lua", "options.lua.bak" }) do
    local plain = SaveSerializer.decode(fs.files[name])
    check(plain ~= nil, levels .. " levels: " .. name .. " is readable again")
    checkRepaired(plain or { mods = {}, emerald = {} }, levels .. " levels, " .. name)
  end
end

-- a one-key write straight onto a damaged file keeps the rest
local fs = memfs({ ["options.lua"] = damaged(806) })
SaveData.saveOptions({ tilt = 1 }, fs)
checkRepaired(SaveData.loadOptions(fs), "partial write")

-- ---- other over-deep files still fail closed

local function deep(key)
  return "return { " .. key .. " = " .. ("{ a = "):rep(200) .. "1" .. (" }"):rep(200) .. " }"
end
eq(SaveData.loadOptions(memfs({ ["options.lua"] = deep("other") })).other, nil,
  "unrelated deep nesting is still refused")
eq(SaveData.loadOptions(memfs({ ["options.lua"] =
  "return { emerald = { emerald = { x = " .. ("{ a = "):rep(200) .. "1" .. (" }"):rep(200) .. " } } }" })).emerald, nil,
  "a file still too deep after folding is refused")
eq(SaveData.loadOptions(memfs({ ["options.lua"] =
  "return " .. ("{ a = "):rep(100000) .. "1" .. (" }"):rep(100000) })).a, nil,
  "a crafted very deep file is refused without an error")

GameVersion.set(before)
T.finish("game3_options_nesting_bug3234")
