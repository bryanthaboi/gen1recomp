-- Run with SOULSILVER_ROM or HEARTGOLD_ROM. Both games include both sets of
-- artwork, so a valid picture by itself does not prove the selection.
local Johto = require("tests.gen4.support.johto")
local T = require("tests.harness").suite(Johto.label .. " opening movie")
local cart = Johto.open()
if not cart then T.finish(); return end
local Opening = require("src.core.game4.title.Opening")
local original = love
local function noop() end
local screens, draws = {}, 0
love = {
  image = {newImageData = function(w, h, format, bytes)
    assert(format == "rgba8" and #bytes == 4*w*h)
    return {getDimensions=function() return w,h end, setFilter=noop, release=noop}
  end},
  graphics = {clear=noop, setBlendMode=noop, setColor=noop, rectangle=noop, push=noop, pop=noop,
    translate=noop, scale=noop, rotate=noop, newImage=function(data) return data end,
    draw=function(image) assert(image); draws=draws+1 end},
}
local game = {dualScreen=true, screen=function(_, n) screens[n] = true end}
local members = {}
local read = cart.member
function cart:member(path, id)
  assert(path == "a/2/6/2")
  members[id] = true
  return read(self, path, id)
end
local movie = Opening.new(cart)
for field = 0,1262 do movie:draw(game, field) end
T.check(screens[1] and screens[2] and draws > 0, "both displays draw the first scene")
for _, id in ipairs({4,5,13,14}) do T.check(members[id], "copyright member " .. id) end
local silver = cart.version == "soulsilver"
for _, pair in ipairs({{0,2},{1,3},{6,8},{7,9},{15,19},{16,20},{17,21},{18,22},{23,27},{24,28},{25,29},{26,30}}) do
  local selected, other = pair[silver and 2 or 1], pair[silver and 1 or 2]
  T.check(members[selected] and not members[other], "uses member " .. selected .. " for this version")
end
love = original
T.finish()
