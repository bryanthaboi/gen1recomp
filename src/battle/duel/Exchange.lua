local Json = require("src.link.Json")

-- Two games run the same battle and tell each other only their own choices.
-- link:send(text) puts a message on an ordered stream; link:take() answers the
-- next one of the other game, or nil and why there will be no more. Once
-- link.late is true, both have the message with which their time ran out.
local Exchange = {}
Exchange.__index = Exchange

Exchange.LONGEST = 2000

function Exchange.new(link, seat)
  return setmetatable({ link = link, seat = seat, at = 0 }, Exchange)
end

function Exchange:put(sum, choice)
  assert(not self.open, "one choice at a time")
  self.at, self.open, self.sum = self.at + 1, true, sum
  self.link:send(Json.encode({ n = self.at, sum = sum, choice = choice }))
end

-- The other game's choice, or nil and "waiting", "gone", "differs" or "bad".
function Exchange:take()
  if self.over then return nil, self.over end
  local text, why = self.link:take()
  if not text then
    if why then self.over = "gone" end
    return nil, self.over or "waiting"
  end
  local ok, said = pcall(Json.decode, #text <= Exchange.LONGEST and text or "")
  if not ok or type(said) ~= "table" or said.n ~= self.at or type(said.choice) ~= "table" then
    self.over = "bad"
  elseif said.sum ~= self.sum then
    self.over = "differs"
  end
  if self.over then return nil, self.over end
  self.open, self.late = false, self.link.late == true
  return said.choice
end

return Exchange
