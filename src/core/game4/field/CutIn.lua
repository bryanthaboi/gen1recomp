-- The pictures of field moves: the banner across the screen with the Pokémon
-- that uses its move, and the flight of Fly (field_move_cut_in.c,
-- field_move_cut_in_effects.c and fly_landing_effect.c). Positions are DS
-- pixels, angles degrees and times field updates. Each function plays one of
-- them inside a Show.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Actors = require("src.core.game4.Actors")
local Portrait = require("src.core.game4.battle.Portrait")
local Shiny = require("src.core.game4.battle.Shiny")
local CutIn = {}
local Stage = {}
Stage.__index = Stage
local path = "a/0/9/3"
local min, max, floor = math.min, math.max, math.floor
local function sine(angle) return math.sin(math.rad(floor(angle))) end
local function cosine(angle) return math.cos(math.rad(floor(angle))) end

-- The streaks that rush past: x, y and speed. The slow ones pass behind the
-- trainer, the fast ones in front of everybody.
local streaks = {{15,63,16},{76,67,16},{128,61,24},{240,69,16},{40,78,24},{72,91,16},{208,86,24},
  {56,116,16},{95,109,24},{159,100,16},{24,126,24},{140,125,24},{221,124,24}}

-- Who flies: the first member of the pictures, and the palette.
local riders = {male={17,6}, female={20,7}, lance={23,8}}

local loaded = setmetatable({}, {__mode="k"})
local function art(cart, rider)
  local sets = loaded[cart] or {}
  loaded[cart] = sets
  local a = sets[rider]
  if not a then
    local first, palette = riders[rider][1], riders[rider][2]
    -- OV2 selects a different set of tiles, map and palette per edition.
    local banner = cart.version == "soulsilver" and 3 or 0
    a = {banner=Art.screen(cart, path, banner, banner+1, banner+2), flyer=Art.cell(cart, path, 11, 12, 0, 6), trainer={},
      streaks={[16]=Art.cell(cart, path, 14, 15, 0, 6), [24]=Art.cell(cart, path, 14, 15, 1, 6)},
      moves=assert(Animation.nanr(Art.member(cart, path, first + 2)))}
    for i = 0, 9 do a.trainer[i] = Art.cell(cart, path, first, first + 1, i, palette) end
    sets[rider] = a
  end
  return a
end

-- The base is where the flying Pokémon picks the rider up.
local function stage(show, x, y, rider)
  local self = setmetatable({age=0, cart=show.game.cart, base={x=128, y=104},
    rider=rider or show.game.player.sprite == Actors.female and "female" or "male",
    trainer={x=x, y=y, scale=1, move=0, since=0}, flyer={scale=1, turn=0, shown=false}}, Stage)
  show.pictures = {self}
  return self
end

function Stage:pose(move)
  self.trainer.move, self.trainer.since = move, self.age
end

-- Pictures that lie over each other, from the back to the front.
function Stage:draw()
  local g = love.graphics
  local a = art(self.cart, self.rider)
  local w = self.window
  local function put(cell, o)
    g.push()
    g.translate(floor(o.x), floor(o.y))
    g.rotate(math.rad(o.turn or 0))
    g.scale(o.scale)
    cell(0, 0)
    g.pop()
  end
  local function streak(speed)
    if not w or w.shut then return end
    for _, s in ipairs(streaks) do
      if s[3] == speed and s[2] - 2 >= w.top and s[2] + 2 <= w.bottom then
        for x = s[1], s[1] + 256, 256 do
          a.streaks[speed]((x + speed * self.age) % 512, s[2])
        end
      end
    end
  end
  local sx, sy, sw, sh = g.getScissor()
  local function open() if sx then g.setScissor(sx, sy, sw, sh) else g.setScissor() end end
  if w then
    local x, y = g.transformPoint(w.left, floor(w.top))
    local x2, y2 = g.transformPoint(w.right, floor(w.bottom))
    g.setScissor(x, y, max(0, x2 - x), max(0, y2 - y))
    if not w.shut then g.draw(a.banner, 0, 0) end
    -- Once the flight begins the sprites may leave the window.
    if self.flying then open() end
  end
  streak(16)
  local t, f = self.trainer, self.flyer
  if f.shown and f.behind then put(a.flyer, f) end
  if t.shown ~= false and (self.flying or w and t.y - 8 >= w.top and t.y + 8 <= w.bottom) then
    put(a.trainer[Animation.frame(a.moves, t.move, self.age - t.since).cell_id], t)
  end
  if f.shown and not f.behind then put(a.flyer, f) end
  local m = self.mon
  if m then g.draw(Portrait.get(self.cart, Portrait.of(m), false, 1, m.female, m.shiny), m.x - 40, 56) end
  streak(24)
  open()
end

-- The window opens, the Pokémon rushes in, calls and rushes on.
local function appear(show, s, mon)
  show:wait(2)
  local w = {left=254, right=255, top=95, bottom=97}
  s.window = w
  show:wait(1)
  repeat
    w.left = max(0, w.left - 64)
    show:wait(1)
  until w.left == 0
  local speed = 2
  repeat
    w.top, w.bottom = max(56, w.top - speed), min(136, w.bottom + speed)
    speed = min(32, speed + 2)
    if w.top == 56 and w.bottom == 136 then s:pose(6) end
    show:wait(1)
  until w.top == 56 and w.bottom == 136
  show:wait(15)
  local m = {species=mon.species, form=mon.form, pid=mon.pid, female=mon.gender == 1 or mon.gender == "female",
    shiny=Shiny.of(show.game.player, mon), x=296}
  s.mon = m
  repeat
    m.x = m.x - 64
    if m.x <= 160 then m.x = 192 end
    show:wait(1)
  until m.x == 192
  speed = -64
  repeat
    speed = speed / 2
    local slow = speed > -2
    if slow then speed = -2; show:cry(mon) end
    m.x = m.x + speed
    show:wait(1)
  until slow
  show:wait(8)
  speed = -1
  repeat
    speed = max(-64, speed * 2)
    m.x = m.x + speed
    show:wait(1)
  until m.x <= -40
  s.mon = nil
end

-- One update of the window as it closes to a line. True once it has.
local function narrow(w, speed)
  w.top, w.bottom = min(95, w.top + speed), max(97, w.bottom - speed)
  if w.top == 95 and w.bottom == 97 then w.shut = true end
  return w.shut
end

function CutIn.banner(show, mon)
  local s = stage(show, 128, 96)
  appear(show, s, mon)
  local speed = 1
  repeat
    local shut = narrow(s.window, speed)
    speed = min(16, speed + 4)
    show:wait(1)
  until shut
  show.pictures = {}
  show:wait(2)
end

-- The flying Pokémon climbs away to the upper right, still far off.
local function takeOff(show, s)
  local f = s.flyer
  local distance, speed, angle = 0, 2, 180
  f.x, f.y, f.turn, f.scale, f.shown = 136, 88, 60, 0.25, true
  show:wait(1)
  repeat
    distance = distance + speed
    if speed < 16 then speed = speed + 4 end
    f.x, f.y = 136 + cosine(315) * distance, 88 + sine(angle) * distance
    if angle < 270 then angle = angle + 4 end
    f.scale, f.turn = min(1, f.scale + 0.125), max(0, f.turn - 6)
    if f.y < -64 then f.shown = false end
    show:wait(1)
  until not f.shown
end

-- It swoops down, takes the trainer along and leaves past the camera. picked
-- runs when the figure on the map gives way to the one in the picture.
local function pickUp(show, s, picked)
  local f, t, x, y = s.flyer, s.trainer, s.base.x, s.base.y
  local distance, speed, angle = 192, 32, 225
  f.x, f.y = x + cosine(315) * distance, y + sine(angle) * distance
  f.turn, f.scale, f.shown = 315, 1.25, true
  show:move(-120, 12)
  repeat
    show:wait(1)
    distance = max(0, distance - speed)
    speed = max(1, speed - 1.5)
    f.x, f.y = x + cosine(315) * distance, y + sine(angle) * distance
    if angle < 270 then angle = angle + 4 end
    f.scale, f.turn = min(1.5, f.scale + 1/16), min(360, f.turn + 8)
    t.scale = min(1.25, t.scale + 1/32)
  until distance == 0
  show:wait(1)
  s:pose(3)
  t.shown = nil
  if picked then picked() else show.hidden = true end
  show:move(0, 12)
  show.game:effect(1608)
  local above, close = t.y - f.y, 0.5
  speed, angle = 0.5, 128
  repeat
    distance, speed = distance + speed, min(16, speed + 1)
    f.x, f.y = x + cosine(angle) * distance, y + sine(128) * distance
    angle, above = min(135, angle + 1), above - 1
    f.scale, t.scale = min(2, f.scale + 1/16), min(2, t.scale + 1/16)
    t.x, t.y = f.x, f.y + above
    if s.window and not s.window.shut then
      narrow(s.window, close)
      close = min(16, close + 0.5)
    end
    show:wait(1)
  until f.y >= 230 and (not s.window or s.window.shut)
  f.shown, t.shown = false, false
end

-- Fly without the partner outside: the banner, then the trainer waits in it.
function CutIn.flight(show, mon)
  local s = stage(show, 128, 96)
  appear(show, s, mon)
  show:wait(3)
  s.flying, show.hidden = true, true
  takeOff(show, s)
  s:pose(1)
  show:wait(20)
  pickUp(show, s)
end

-- The partner flies itself: it leaves its tile and comes back large.
function CutIn.partnerFlight(show)
  local s = stage(show, 128, 84)
  s.flying, s.trainer.shown = true, false
  s:pose(1)
  show:wait(20)
  pickUp(show, s)
end

-- Somebody else leaves, so many pixels away from the player: Lance.
function CutIn.riderFlight(show, east, south, picked)
  local s = stage(show, 128 + east, 84 + south, "lance")
  s.base.x, s.base.y = 128 + east, 104 + south
  s.flying, s.trainer.shown = true, false
  s:pose(1)
  show:wait(20)
  pickUp(show, s, picked)
end

-- Out of a white screen, down to the player's tile and off again.
function CutIn.landing(show)
  local s = stage(show, 128, 93)
  local f, t = s.flyer, s.trainer
  s.flying, show.hidden = true, true
  show:wait(1)
  local radius, speed, angle = 192, 32, 45
  local function place(scale)
    f.x, f.y = 128 + cosine(45) * radius, 111 + sine(angle) * radius
    f.scale, t.x, t.y, t.scale = scale, f.x, f.y - 18, scale
  end
  place(2)
  f.turn, f.shown, f.behind = 350, true, true
  s:pose(2)
  show:move(-120, 12)
  show:fadeIn(true)
  repeat
    show:wait(1)
    radius = max(0, radius - speed)
    speed = max(1, speed - 1.75)
    place(max(1, f.scale - 0.25))
    if angle < 90 then angle = angle + 4 end
  until radius == 0
  show:wait(1)
  -- The trainer hops off while the Pokémon climbs, turning.
  s:pose(4)
  show:move(0, 12)
  local hops, foot, from = {4, 6, 7, 8}, t.y, s.age
  local function hop() t.y = foot - hops[min(4, s.age - from + 1)] end
  speed, angle = 1.5, 128
  repeat
    radius, speed = radius + speed, min(16, speed + 1)
    f.x, f.y = 128 + cosine(angle) * radius, 111 - sine(128) * radius
    angle, f.turn = min(160, angle + 1), f.turn + 2
    hop()
    show:wait(1)
  until f.y <= -16
  hop()
  f.shown = false
  s:pose(1)
  show:wait(19)
  -- And shrinks into the distance.
  radius, speed = 128, 2
  f.turn, f.scale, f.shown = 0, 1, true
  s:pose(6)
  repeat
    radius, speed = max(0, radius - speed), min(16, speed + 2)
    f.x, f.y = 136 + cosine(315) * radius, 79 + sine(315) * radius
    f.scale, f.turn = max(0.25, f.scale - 0.125), min(60, f.turn + 6)
    if radius == 0 then f.shown = false end
    show:wait(1)
  until radius == 0
  show:wait(7)
  s:pose(1)
  show.hidden = nil
  show:wait(2)
  t.shown = false
  show:wait(6)
  show.pictures = {}
end

return CutIn
