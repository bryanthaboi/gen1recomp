-- Buena's password: 821. Thirty words, three of them on offer each day, are
-- messages 40 to 69 of the studio's bank. The radio reads out the right one.
local set = tostring(0x4033)
local Buena = {}

-- Save_VarsFlags_UpdateBuenasPasswordSet: another word when the date changes.
function Buena.newDay(p)
  local word = math.random(0,29)
  if word==(p.vars[set] or 0) then word = (word+1)%30 end
  p.vars[set] = word
end

Buena.ops = {
  -- The first of the three messages, and which of them is right.
  [821]={"GetBuenasPassword","hh",run=function(s,first,right)
    local word = (s.p.vars[set] or 0)%30
    s:set(first,40+word-word%3)
    s:set(right,word%3)
  end},
}
return Buena
