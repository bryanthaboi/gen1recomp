-- A trade between friends: each shows one Pokémon, and both agree or not.
local Client = require("src.online.global.Talks")
local Swap = {}
local TRADE = 194

local function part(self, gone)
  self.link = nil
  self.friends.terminal:cancel()
  if not gone then self:during({778, 102}, function() return self.talks:stop() end) end
end

local function stop(self) return self:ask({TRADE, 10}) end

-- Says one step and hears that of the other, or answers nil when it is over.
local function step(self, kind, value)
  self.link:post({[kind == "offer" and "records" or kind]=value})
  self:say({TRADE, 15})
  self.busy = true
  local answer, over
  while true do
    answer, over = self.link:take()
    if answer ~= nil or over then break end
    if self:poll() == "x" and kind == "offer" then
      self.busy = nil
      if stop(self) then
        part(self)
        return
      end
      self:say({TRADE, 15})
      self.busy = true
    end
  end
  self.busy = nil
  self:hush()
  if answer ~= nil and Client.sound[kind](answer, self.cargo, self.got.level, 1) then return answer end
  part(self, over == "gone")
  self:tell(over == "lost" and {800, 14} or {778, 18}, {self.got.rival.name})
end

local function offer(self)
  while true do
    local ref, mon = self:pick(true)
    if ref then return ref, mon end
    if stop(self) then
      part(self)
      return
    end
  end
end

-- Answers whether a trade was made.
function Swap:swap(got)
  self.got, self.link = got, self.talks:link(got.match)
  local ref, mon, theirs
  while true do
    ref, mon = offer(self)
    theirs = ref and step(self, "offer", {self.cargo:pack(mon)})
    if not theirs or not step(self, "pick", 1) then break end
    local shown = self:sheet(theirs[1])
    self:turn({lower=self.detail4, mon=shown, trainer=got.rival.name})
    if not self:dual() then self.view = 2 end
    local _, why = self.cargo:space(shown.item)
    local agreed
    if why == "mail" and ref.where == "box" then self:tell(28)
    else agreed = self:ask({TRADE, 14}) end
    local other = step(self, "agree", agreed == true)
    if other == nil then
      ref = nil
      break
    end
    if agreed and other then break end
    self:tell(2, {self:called(agreed and shown or mon)})
  end
  self.got, self.link = nil, nil
  if not (ref and theirs) then return false end
  return self:made(self:during({TRADE, 15}, function() return self.gts:talk(ref, got.match) end))
end

function Swap:made(out)
  local received = out.what == "received"
  if out.refusal then
    self:tell({800, 14})
    out.refusal = nil
  end
  self:report(out)
  return received
end

-- What is still under way from before comes first. Answers whether it is over.
function Swap:settled()
  if self.gts:holding() then self:made(self:during({TRADE, 15}, function() return self.gts:settle() end)) end
  return not self.gts:holding()
end

return Swap
