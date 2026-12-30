-- Sentences put together from words, for the Union Room and the greeting before
-- a wireless battle. The letters' word picker writes them, in the same form:
-- {bank=0 to 4,number,words}. A build without it answers as if the player had
-- given up.
local Chat={}

local function part(name)
  local ok,module=pcall(require,"src.core.game4."..name)
  return ok and module or nil
end

-- Bank 4 holds the greetings of the Union Room (295 in a/0/2/7).
function Chat.new() return {bank=4,number=0,words={}} end

-- done gets the sentence, or nil. always asks before leaving even when
-- nothing has changed.
function Chat.write(game,line,done,always)
  local picker=part("mail.EasyChat")
  if not picker then return done() end
  picker.message(game,line or Chat.new(),done,always)
end

function Chat.word(cart,id)
  local Mail=part("Mail")
  return Mail and Mail.word(cart,id) or ""
end

-- The sentence as text, with its line break.
local banks={[0]=294,296,292,293,295}
function Chat.text(game,line)
  local words={}
  for i=1,2 do words[i]=line.words[i] and Chat.word(game.cart,line.words[i]) or "" end
  return game.dialogue:message(banks[line.bank],line.number,words,true) or ""
end

return Chat
