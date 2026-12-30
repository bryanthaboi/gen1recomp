-- src/wifi_plaza/wifi_plaza_room.c:1660
local Trainer = require("src.core.game4.battle.Trainer")
local Panel = {}
local floor = math.floor

local MALE, FEMALE = 86, 87
local TILES, BACK, BUTTON, PICTURE, CARD = 0x36, 0x37, 0x38, 0x1B, 92
local PUSH = {[0]=0, 9, 6}
local FONT = 999
local HIT = {40, 32, 216, 160}

local sepia = [[
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    vec4 p = Texel(tex, uv);
    float gray = dot(p.rgb, vec3(76.0, 151.0, 29.0) / 256.0);
    return vec4(gray, gray * 200.0 / 256.0, gray * 128.0 / 256.0, p.a);
  }
]]

-- src/font.c:174
function Panel:inks() self.kit.colors[self.kit.path..FONT] = self.kit:palette(7, "a/0/1/6") end

Panel.sets = {}
for i = 0, 8 do Panel.sets[i] = {0x3D+3*i, 0x3C+3*i, 0x3B+3*i, 0x59, own=true} end

function Panel:press(x, y)
  if x < HIT[1] or x >= HIT[3] or y < HIT[2] or y >= HIT[4] or self.card or not self.panel then return false end
  self.pushed = 6
  return true
end

local function toy(self, pal)
  local kit, one = self.kit, self.own
  local state = one.playing and 2 or (self.pushed or 0) > 0 and 1 or 0
  love.graphics.draw(kit:layer(TILES, BACK, pal))
  love.graphics.draw(kit:layer(TILES, BUTTON+state, pal, {key="button"}))
  love.graphics.draw(kit:layer(one.toy, PICTURE+one.toy, pal), 0, -PUSH[state])
  kit:print(self:line(63), 8, 4, pal, 15, 15, 14)
end

local function card(self, who)
  local g, kit = love.graphics, self.kit
  local pal = who.gender == 1 and FEMALE or MALE
  local ink, shade = who.gender == 1 and 3 or 7, who.gender == 1 and 4 or 8
  kit:back(pal)
  local look = who == self.own and self.data.looks[who.gender] or self.data.looks[who.look]
  self.portraits = self.portraits or {}
  self.portraits[look.class] = self.portraits[look.class] or {class=look.class}
  self.sepia = self.sepia or g.newShader(sepia)
  g.setShader(self.sepia)
  Trainer.draw(self.cart, self.portraits[look.class], look.x-40, look.y-40, 9)
  g.setShader()
  g.draw(kit:layer(TILES, CARD, pal))
  local function line(id, value, y)
    kit:print(self:line(id), 64, y, FONT, 0, ink, shade)
    kit:print(value, 186, y, FONT, 0, 1, 2, "right")
  end
  line(44, ("%05d"):format(who.number), 16)
  line(45, who.name, 32)
  kit:print(self:line(46), 8, 56, FONT, 0, ink, shade)
  kit:print(self:line(55), 40, 72, FONT, 0, 1, 2)
  kit:print(self:line(48), 8, 112, FONT, 0, ink, shade)
  for i, kind in ipairs(who.types) do kit.ui:typeIcon(kind, 208, 16*i) end
  kit:sprite(floor(who.toy/3), who.toy%3, 208, 152, {tick=self.tick*2})
end

function Panel:panels()
  local kit = self.kit
  local pal = self.player.sprite == 97 and FEMALE or MALE
  kit:back(pal)
  if self.panel then
    if self.card then card(self, self.card) else toy(self, pal) end
  end
  love.graphics.setColor(1,1,1)
end

return Panel
