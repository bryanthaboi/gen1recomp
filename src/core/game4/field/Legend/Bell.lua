-- The Clear Bell or Tidal Bell above the player: it rises out of the Bag, hangs there and
-- rings, alone or with the bells around it.
-- Reference: Field3dObjectTaskUpdate_ClearBellCutscene.
local Bell = {}
Bell.__index = Bell

-- Models and clips of demo/legend, and how many pictures the clips have.
local bell, ringing, corner = 18, 25, 32
local rising, resting, waves, cornerWaves = {19,20,21}, {22,23,24}, {26,27}, {33}
local rise, rest, ring = 61, 61, 31
-- From the player to each corner bell, in model units (OV2 0x2250D8E..0x2250E84,
-- 0x2251168..0x2251176): 4 on the Bell Tower, 2 in Whirl Islands B3F.
local cornersByVersion = {
  heartgold = {{200,-73,144}, {-198,-73,144}, {200,-73,-270}, {-198,-73,-270}},
  soulsilver = {{128,32,-180}, {-128,32,-180}},
}

function Bell.new(x, y, z, version)
  local corners = cornersByVersion[version] or cornersByVersion.heartgold
  return setmetatable({x=x, y=y, z=z, n=0, frame=0, corners=corners}, Bell)
end

function Bell:rise() self.state, self.n = "rise", 0 end

function Bell:ring(alone)
  if alone ~= nil then self.alone = alone end
  self.state, self.n = "ring", 0
end

-- The ticks until it only hangs there.
function Bell:left()
  if self.state == "rise" then return rise+1-self.n end
  return self.state == "ring" and ring+1-self.n or 0
end

function Bell:tick()
  local state = self.state
  if not state then return end
  self.n = self.n+1
  if state == "rise" then
    if self.n > rise then self.state, self.frame = "rest", 0 end
  elseif state == "rest" or self.n > 1 then
    self.frame = (self.frame+1)%rest
    if state == "ring" and self.n > ring then self.state = "rest" end
  end
end

-- What to draw: model, clips, tick and place.
function Bell:models()
  local list, n = {}, self.n
  local function add(model, clips, tick, at)
    list[#list+1] = {model=model, clips=clips, tick=tick,
      x=self.x+(at and at[1] or 0), y=self.y+(at and at[2] or 0), z=self.z+(at and at[3] or 0)}
  end
  if self.state == "rise" then
    if n > 0 then add(bell, rising, n-1) end
  elseif self.state == "ring" and n > 0 then
    add(ringing, waves, n-1)
    if not self.alone then for _, at in ipairs(self.corners) do add(corner, cornerWaves, n-1, at) end end
  elseif self.state then add(bell, resting, self.frame) end
  return list
end

return Bell
