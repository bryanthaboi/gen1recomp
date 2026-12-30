local DSSong = {}
DSSong.__index = DSSong

local function open(path) return assert(love.sound.newDecoder(path)) end

function DSSong.new(record, rate)
  local self = setmetatable({ rate = rate, position = 0, count = 0, looping = not record.once, level = 0 }, DSSong)
  self.decoder, self.path = open(record.file), record.loopFile or record.file
  if record.loopFile then open(record.loopFile):release() end
  self.step, self.channels = self.decoder:getSampleRate() / rate, self.decoder:getChannelCount()
  return self
end

function DSSong:setTrackVolume() end

local function advance(self)
  if self.block then self.block:release() end
  self.block = self.decoder:decode()
  if not self.block then
    if not self.looping then return false end
    self.decoder:release()
    self.decoder = open(self.path)
    self.step, self.channels = self.decoder:getSampleRate() / self.rate, self.decoder:getChannelCount()
    self.block = self.decoder:decode()
    if not self.block then return false end
  end
  self.position, self.count = self.position - self.count, self.block:getSampleCount()
  return true
end

function DSSong:render(left, right, count, speed)
  for i = 1, count do
    while self.position >= self.count do
      if self.ended or not advance(self) then
        self.ended = true
        return false
      end
    end
    local at = math.floor(self.position)
    local l = self.block:getSample(at, 1)
    left[i] = left[i] + l
    right[i] = right[i] + (self.channels > 1 and self.block:getSample(at, 2) or l)
    self.position = self.position + self.step * (speed or 1)
  end
  return true
end

function DSSong.cry(path)
  local data = love.sound.newSoundData(path)
  local channels, out = data:getChannelCount(), {}
  for i = 0, data:getSampleCount() - 1 do
    local value = data:getSample(i, 1)
    if channels > 1 then value = (value + data:getSample(i, 2)) / 2 end
    out[i + 1] = string.char(math.floor(math.max(-1, math.min(1, value)) * 127 + 0.5) % 256)
  end
  local rate = data:getSampleRate()
  data:release()
  return table.concat(out), rate
end

return DSSong
