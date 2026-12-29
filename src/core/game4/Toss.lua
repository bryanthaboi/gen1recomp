-- How many of an item to throw away or to sell, on the lower half of the Bag
-- (BagApp_State_TrashQuantityInput, _SellQuantityInput). Every digit has a
-- button for more and one for less, then comes the word for it and CANCEL.
local Art = require("src.core.game4.UiArt")
local Sound = require("src.core.game4.field.Sound")
local Toss = {}
Toss.__index = Toss
local floor = math.floor
local path = "a/0/1/5"
-- One of the arrows goes down for this many frames of the Bag.
local pressed = 4

-- done gets the number, or nil after CANCEL. each is what a shop gives for
-- one: there are two digits then and not three.
function Toss.new(bag, max, done, each)
  return setmetatable({bag=bag, max=max, done=done, each=each, count=1, places=each and 2 or 3,
    digits=max>99 and 3 or max>9 and 2 or 1}, Toss)
end

-- Past either end it goes on at the other, but only from there.
local function step(self, by)
  local n, max = self.count, self.max
  if by > 0 then self.count = n == max and 1 or math.min(max, n+by)
  else self.count = n == 1 and max or math.max(1, n+by) end
  Sound.effect(self.bag, 1591)
end

local steps = {up=1, down=-1, left=-10, right=10}
function Toss:keypressed(key)
  if steps[key] then return step(self, steps[key]) end
  if key == "x" or key == "escape" or key == "backspace" then
    Sound.effect(self.bag, Sound.cancel)
    self.bag:flashing("cancel", function() self.done() end)
  elseif key == "z" or key == "return" or key == "space" then
    Sound.effect(self.bag, Sound.select)
    self.bag:flashing("word", function()
      self.over = true
      self.done(self.count)
    end)
  end
end

-- In DS pixels (sTouchHitboxes_TrashQuantity, _SellQuantity).
function Toss:touch(x, y)
  if y >= 168 and y < 192 then
    if x >= 96 and x <= 173 then return self:keypressed("z") elseif x >= 178 then return self:keypressed("x") end
  end
  local place = floor((x-120)/32)
  local up, down = y >= 88 and y <= 111, y >= 136 and y <= 159
  if place < self.places-self.digits or place >= self.places or not (up or down) then return end
  self.pushed = {place=place, up=up, at=self.bag.elapsed}
  step(self, (up and 1 or -1)*10^(self.places-1-place))
end

function Toss:draw()
  local g, bag = love.graphics, self.bag
  local art = self.art
  if not art then
    local function cell(id, bank) return Art.cell(bag.cart, path, 51, 49, id, 47, bank or 8) end
    art = {up=cell(25), down=cell(27), upLit=cell(26), downLit=cell(28), word=cell(37), wordLit=cell(37, 9),
      cancel=cell(39), cancelLit=cell(39, 9)}
    self.art = art
  end
  local ink = {color={1,1,1}, shadow={0.29,0.29,0.29}, align="center"}
  local pushed = self.pushed
  if pushed and (bag.elapsed - pushed.at)*30 >= pressed then pushed = nil end
  g.setColor(1, 1, 1)
  for i = 0, self.places-1 do
    if i >= self.places-self.digits and not self.over then
      local on = pushed and pushed.place == i;
      (on and pushed.up and art.upLit or art.up)(136+32*i, 104);
      (on and not pushed.up and art.downLit or art.down)(136+32*i, 152)
    end
    bag.font:draw(tostring(floor(self.count/10^(self.places-1-i))%10), 128+32*i, 116)
  end
  if self.each then
    bag:amount(83, self.count*self.each, 192, 116)
  end
  if self.over then return end
  g.setColor(1, 1, 1);
  (bag:glows("word") and art.wordLit or art.word)(136, 176);
  (bag:glows("cancel") and art.cancelLit or art.cancel)(224, 176)
  bag.font:draw(bag.messages:message(10, self.each and 86 or 1), 135, 168, ink)
  bag.font:draw(bag.messages:message(10, 8), 224, 168, ink)
end

return Toss
