package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")
local VoidFill = require("src.core.ds.VoidFill")

local opts = {}
for gen, key in pairs({ [4] = "heartgoldVoidFill", [5] = "blackVoidFill" }) do
  T.eq(VoidFill.get(opts, gen), "fade", key .. " starts on FADE")
  for _, mode in ipairs({ "water", "trees", "black", "fade" }) do
    VoidFill.step(opts, 1, gen)
    T.eq(opts[key], mode, key .. " steps to " .. mode)
  end
  VoidFill.step(opts, -1, gen)
  T.eq(opts[key], "black", key .. " steps back")
end

local cells = {
  { 1, "a" }, { 208, "t" }, { 208, "t" }, false,
  { 209, "w" }, { 209, "w" }, { 209, "w" }, { 2, "b" },
}
local void = VoidFill.new({ [208] = "trees", [209] = "water" }, 8, 1, function(x)
  local cell = cells[x + 1]
  if cell then return cell[1], cell[2] end
end)
T.eq(void:border("a", "fade").model, 208, "FADE takes the filler next to the map")
T.eq(void:border("b", "fade").model, 209, "each map has its own")
T.eq(void:border("a", "water").model, 209, "WATER is water everywhere")
T.eq(void:border("b", "trees").model, 208, "TREES is trees everywhere")
T.eq(void:beside(7, 0).x, 6, "the closest filler gives the altitude")

VoidFill.mode = "fade"
local sheets = void:sheets("a", 0)
T.eq(#sheets, 1, "one filler at rest")
T.eq(sheets[1].share, 0, "all of it")
sheets = void:sheets("b", 1 / 6)
T.eq(#sheets, 2, "two fillers while they fade")
T.eq(sheets[1].share, -sheets[2].share, "that share the pixels")
T.check(sheets[2].share > 0 and sheets[2].share < 1, "part of the way in")
sheets = void:sheets("b", 1)
T.eq(#sheets, 1, "and one after 20 ticks")
T.eq(sheets[1].fill.model, 209, "the new one")
VoidFill.mode = "black"
void:sheets("b", 1)
T.eq(#void:sheets("b", 2), 0, "BLACK draws nothing")

local Launcher = require("src.import.LauncherSettings")
T.check(Launcher ~= nil, "launcher settings load")
T.finish("DS void fill")
