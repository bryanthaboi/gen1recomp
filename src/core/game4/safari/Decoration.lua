-- What can be placed in an area of the Safari Zone (safari_decoration.c): the
-- list on the lower screen, and the chosen object with a few words about it on
-- the upper one.
local Art = require("src.core.game4.UiArt")
local Clips = require("src.import.gen5.Animation")
local Panel = require("src.core.game4.safari.Panel")
local Props = require("src.core.game4.Props")
local Shading = require("src.core.game4.field.Shading")
local Widgets = require("src.core.game4.battle.Widgets")
local Zone = require("src.core.game4.safari.Zone")
local Decoration = setmetatable({}, {__index=Panel})
Decoration.__index = Decoration
local path, bank = "a/2/2/3", 430
local floor = math.floor
local yield = coroutine.yield
local select, turn, move, refuse = 1500, 1505, 1509, 1523
local perPage, back = 6, 6
-- Messages after 4: why something can't be placed.
local NOROOM, LAND, WATER, FULL = 0, 1, 2, 3

local boxes = {}
for i = 0, 5 do
  local top, left = 40+40*floor(i/2), 128*(i%2)
  boxes[i+1] = {top, top+32, left, left+128}
end
boxes[7], boxes[8], boxes[9] = {168, 192, 192, 256}, {164, 188, 9, 55}, {164, 188, 49, 95}
local header = {0, 32, 0, 256}

local function text(self, id, values) return self.game.dialogue:message(bank, id, values, true) end

-- ------- the scene

local function current(self) return self.at < perPage and self.list[self.page*perPage+self.at+1] or nil end

-- nil if it can be placed.
local function trouble(self, id)
  local object, spots = Zone.object(self.cart, id), self.spots
  if self.left == 0 then return FULL end
  if (spots.wet or false) ~= object.animated then return spots.wet and WATER or LAND end
  if not spots[object.width.."x"..object.height] then return NOROOM end
end

local function flip(self, way)
  self.page, self.arrow = self.page+way, way
  self:effect(turn)
  self.turning = true
  for _ = 1, 3 do yield() end
  self.turning, self.arrow, self.since = nil, nil, self.ticks
  self:clear()
end

-- One row further, the last of the four being Return, or one column and then
-- one page.
local function step(self, key)
  local column, row = self.at%2, floor(self.at/2)
  if key == "up" then row = (row+3)%4
  elseif key == "down" then row = (row+1)%4
  elseif row == 3 then return
  elseif key == "right" then
    if column == 1 then
      if self.page+1 >= self.pages then return end
      self.at = 2*row
      return flip(self, 1)
    end
    column = 1
  else
    if column == 0 then
      if self.page == 0 then return end
      self.at = 2*row+1
      return flip(self, -1)
    end
    column = 0
  end
  self.at, self.since = column+2*row, self.ticks
  self:effect(move)
end

local function place(self, id)
  local object = Zone.object(self.cart, id)
  local spot = self.spots[object.width.."x"..object.height]
  local game = self.game
  Zone.add(self.place, id, spot.x%32, self.spots.y, spot.z%32)
  Zone.arrange(game.world, game.player)
end

local function play(self)
  while true do
    local key, x, y = self:tick()
    local at = x and Panel.hit(boxes, x, y)
    if x and not self.game.dualScreen and Panel.hit({header}, x, y) then self.peek = true end
    if at == 7 then
      if self.page > 0 then flip(self, -1) end
    elseif at == 8 then
      if self.page+1 < self.pages then flip(self, 1) end
    elseif at and at < back then
      if at ~= self.at then self.at, self.since = at, self.ticks end
      key = "z"
    elseif at then
      self.at, key = at, "x"
    end
    if key == "x" or key == "z" and self.at >= back then
      self:effect(select)
      self.pressed = self.ticks
      return
    elseif key == "z" and current(self) then
      local id = current(self)
      local why = trouble(self, id)
      if why then
        self:effect(refuse)
        self.error = why
        repeat key, x = self:tick() until key == "z" or key == "x" or x
        self:effect(move)
        self.error = nil
      else
        self:effect(select)
        self.confirm = true
        if self:ask(4) then
          place(self, id)
          return id
        end
        self.confirm = false
      end
    elseif key == "up" or key == "down" or key == "left" or key == "right" then step(self, key) end
  end
end

-- spots are those of Place.lua. done(id) says what was placed, if anything.
function Decoration.new(game, done, spots)
  local self
  self = Panel.open(Decoration, game, function(id)
    -- The field remembers where the cursor was, but doesn't save it.
    game.safariCursor = math.min(self.at, perPage-1)+perPage*self.page
    if self.models then self:release() end
    done(id)
  end, play)
  local p = game.player
  self.spots, self.place = spots, Zone.state(game.cart, p).sets[1][spots.area]
  self.list, self.female = Zone.available(game.cart, p), Zone.female(p)
  self.left, self.pages = Zone.full-#self.place.objects, math.ceil(#self.list/perPage)
  local last = game.safariCursor or 0
  self.at, self.page, self.since = last%perPage, floor(last/perPage), 0
  if self.page >= self.pages then self.page = 0 end
  return self
end

-- ------- the pictures

local function load(self)
  local cart, g = self.cart, love.graphics
  local art = {ui=Widgets.new(cart), cells={}, entries={}}
  art.wall = Art.screen(cart, path, 1, 2, 0, {opaque=true})
  art.board = Art.screen(cart, path, 1, 3, 0)
  art.list = Art.screen(cart, path, 5, 6, 4, {opaque=true})
  art.asking = Art.screen(cart, path, 5, 7, 4, {opaque=true})
  art.entry = Art.screen(cart, path, 5, 8, 4)
  for i = 0, 1 do art.entries[i] = g.newQuad(128*i, 0, 128, 32, 256, 192) end
  art.header = g.newQuad(0, 0, 256, 32, 256, 192)
  for i = 0, 10 do art.cells[i] = Art.cell(cart, path, 10, 11, i, 9) end
  art.moves = assert(Clips.nanr(Art.member(cart, path, 12)))
  art.lower, art.upper = Widgets.colors(cart, path, 4), Widgets.colors(cart, path, 0)
  art.font = Widgets.colors(cart, "a/0/1/6", 8)
  self.art, self.models = art, {}
end

function Decoration:release()
  local Model = require("src.core.game4.field.Legend.Model")
  for _, parts in pairs(self.models) do Model.release(parts) end
  self.models = nil
end

local function model(self, id)
  local parts = self.models[id]
  if not parts then
    local member = Zone.model(self.cart, id, self.female)
    parts = self.game.scene:show("a/0/4/0", member)
    parts.motion.archive = nil -- the clips are those of the field
    parts.clips = Props.clips(self.cart, true, member)
    if parts.clips.flags == 8 then parts.clips = {} end -- the lamp doesn't change here
    self.models[id] = parts
  end
  return parts
end

-- The camera looks at each object from its own distance, 0xDD62 being the
-- angle and 0x5C1 half of what it sees.
local pitch, half = (65536-0xDD62)*math.pi/32768, 0x5C1*math.pi/32768
local function drawModel(self, id)
  local g, scene = love.graphics, self.game.scene
  local parts, camera = model(self, id), Zone.data(self.cart).cameras
  scene.play(parts, parts.clips, self.ticks-self.since)
  local program, inv = scene.shader, 1/camera.u16(8*id)
  g.push("all")
  g.origin()
  if scene.targets then
    g.setCanvas(scene.targets)
    g.clear(0, 0, 0, 0, 0, 1)
  end
  g.translate(256, 192)
  g.scale(2*96*inv/math.tan(half))
  g.setDepthMode("lequal", true)
  g.setShader(program)
  program:send("camera", {math.sin(pitch), math.cos(pitch), inv})
  program:send("nearClip", 100)
  program:send("billboard", false)
  program:send("offset", {-camera.s16(8*id+2), -camera.s16(8*id+4), -camera.s16(8*id+6)})
  local bind = Shading.bind(program, nil, 0, scene.edges)
  for _, clear in ipairs({false, true}) do
    g.setDepthMode("lequal", not clear)
    for _, part in ipairs(parts) do
      local solid = part.alpha == 1
      if part.alpha > 0 and (clear and (not solid or part.blended) or not clear and solid) then
        bind(part.material, clear, part.blended and solid)
        local faces = part.material.faces
        g.setMeshCullMode(faces == 2 and "back" or faces == 1 and "front" or "none")
        g.setColor(1, 1, 1, part.alpha)
        g.draw(part.mesh)
      end
    end
  end
  g.pop()
  if scene.edges then
    g.push("all")
    g.origin()
    Shading.finish(g, scene.edges, scene.targets[1], 0)
    g.pop()
  end
end

local function sprite(self, anim, x, y, since)
  self.art.cells[Clips.frame(self.art.moves, anim, since and 2*(self.ticks-since) or 0).cell_id](x, y)
end

-- What it is and what it looks like.
local function drawUpper(self)
  local g, art = love.graphics, self.art
  local id = not self.turning and current(self)
  g.draw(art.wall)
  g.draw(art.board)
  if not id then return end
  drawModel(self, id)
  art.ui.normal:draw(text(self, 38+id), 16, 144, {color=art.upper[17], shadow=art.upper[18]})
end

local function drawPrompt(self)
  local art = self.art
  local words
  if self.confirm then words = text(self, 0, {text(self, 14+current(self))})
  elseif self.left == 0 then words = text(self, 3)
  else words = text(self, 2, {("%2d"):format(self.left)}) end
  art.ui.normal:draw(words, 16, 8, {color=art.lower[4*16+3], shadow=art.lower[4*16+4]})
end

local function drawBack(self, state)
  local art = self.art
  sprite(self, 2+state, 224, 180, state == 1 and self.pressed)
  local first = state == 2 and 1 or 7
  art.ui.bold:draw(text(self, 8), 224, 172, {color=art.font[first], shadow=art.font[state == 2 and 2 or 15], align="center"})
end

local function drawLower(self)
  local g, art = love.graphics, self.art
  local ink = {color=art.lower[4*16+1], shadow=art.lower[4*16+2], align="center"}
  if self.confirm then
    if self.game.dualScreen then
      g.draw(art.asking)
      art.ui.bold:draw(text(self, 14+current(self)), 128, 64, ink)
      drawBack(self, 2)
    else
      -- With one screen the object itself is shown where its name would be.
      drawUpper(self)
      g.draw(art.list, art.header)
    end
    drawPrompt(self)
    return self:drawQuestion()
  end
  g.draw(art.list)
  -- What was on the old page stays until the new one is there.
  local page = self.page-(self.turning and self.arrow or 0)
  for i = 0, perPage-1 do
    local id = self.list[page*perPage+i+1]
    if id then
      local x, y = 128*(i%2), 40+40*floor(i/2)
      g.draw(art.entry, art.entries[trouble(self, id) and 1 or 0], x, y)
      art.ui.bold:draw(text(self, 14+id), x+64, y+8, ink)
    end
  end
  art.ui.normal:draw(text(self, 12, {tostring(page+1), tostring(self.pages)}), 104, 168,
    {color=art.lower[4*16+3], shadow=art.lower[4*16+4]})
  drawBack(self, self.pressed and 1 or 0)
  sprite(self, self.arrow == -1 and 6 or page == 0 and 7 or 5, 32, 176)
  sprite(self, self.arrow == 1 and 9 or page == self.pages-1 and 10 or 8, 72, 176)
  if self.at >= back then sprite(self, 1, 224, 180) else sprite(self, 0, 128*(self.at%2), 40*(floor(self.at/2)+1)) end
  drawPrompt(self)
  if not self.game.dualScreen then Panel.tag(art.ui.normal, "INFO", 236, 8) end
  if self.error then
    local settings = self.game.player.settings
    art.ui:partyMessage(text(self, 4+self.error), settings and settings[6], 27, 2, {color=art.font[1], shadow=art.font[2]})
  end
end

function Decoration:draw()
  if not self.art then load(self) end
  self:screens(drawLower, drawUpper)
end

return Decoration
