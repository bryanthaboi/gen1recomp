-- Letters. Program 0x02008eac and overlay 136: a kind for items 137 to 148,
-- the writer, three sentences of up to two words, and one word at the end.
-- A Pokémon carries its letter, and the PC keeps 20 more in p.mailbox.
local Inventory=require("src.core.game5.Inventory")
local Phrases=require("src.core.game5.script.Phrases")
local Mail={art="a/1/5/5",slots=20}
local first,last,blank=137,148,Phrases.blank

-- Overlay 136 0x021c77a1: the sentences printed on the first seven kinds.
-- They come from bank 95.
local printed={[0]={0,1,2},{3,4,5},{6,7,8},{9,10,20},{11,12,13},{14,15,16},{17,18,19}}
local PRINTED=5

function Mail.is(item) return item~=nil and item>=first and item<=last end
function Mail.item(letter) return first+letter.kind end
function Mail.fixed(letter) return printed[letter.kind]~=nil end

function Mail.new(p,item)
  local letter={kind=item-first,author=p and p.name or "",gender=p and p.gender or "boy",
    trainer=p and p.trainerId or 0,lines={},word=blank}
  for i=1,3 do
    local own=printed[letter.kind]
    letter.lines[i]={own and PRINTED or 0,own and own[i] or blank,blank,blank}
  end
  return letter
end

-- Overlay 20 0x02185f80 and its table at 0x02187da4: Bianca's letter waits
-- in the Mailbox of every new game.
function Mail.welcome(g)
  g.player.mailbox={{kind=3,author=g.text:get(190,59),gender="girl",trainer=0,word=0x58f,
    lines={{PRINTED,9,0x582,blank},{PRINTED,10,0x675,blank},{PRINTED,20,0x582,0x80a}}}}
end

-- A letter counts once a sentence or the last word is chosen.
function Mail.written(letter)
  for _,line in ipairs(letter.lines) do
    if line[2]~=blank and (line[3]~=blank or not Mail.fixed(letter)) then return true end
  end
  return letter.word~=blank
end

function Mail.held(mon)
  if not mon or not Mail.is(mon.item) then return end
  local letter=mon.mail
  if not letter or Mail.item(letter)~=mon.item then letter=Mail.new(nil,mon.item) end
  return letter
end

function Mail.give(mon,letter)
  mon.item,mon.mail=Mail.item(letter),letter
end

function Mail.store(p,mon)
  local box=p.mailbox or {}
  if #box>=Mail.slots then return false end
  box[#box+1]=Mail.held(mon)
  p.mailbox,mon.item,mon.mail=box,nil,nil
  return true
end

-- Without its message a letter is an item again.
function Mail.remove(p,mon)
  if not Inventory.add(p,mon.item) then return false end
  mon.item,mon.mail=nil,nil
  return true
end

-- An older import has no paper.
function Mail.missing(g)
  if pcall(g.cart.archive,g.cart,Mail.art) then return false end
  g:say("Missing or damaged Mail data. Please re-import Black.")
  return true
end

local function whole(v,limit) return type(v)=="number" and v>=0 and v<=limit and v%1==0 end

function Mail.valid(letter)
  if type(letter)~="table" or not whole(letter.kind,last-first) or type(letter.author)~="string"
    or #letter.author>32 or letter.author:find("%c") or letter.gender~="boy" and letter.gender~="girl"
    or not whole(letter.trainer,65535) or not whole(letter.word,65535)
    or type(letter.lines)~="table" or #letter.lines~=3 then return false end
  for _,line in ipairs(letter.lines) do
    if type(line)~="table" or #line~=4 or not whole(line[1],6) then return false end
    for i=2,4 do if not whole(line[i],65535) then return false end end
  end
  return true
end

function Mail.validBox(box)
  if box==nil then return true end
  if type(box)~="table" or #box>Mail.slots then return false end
  local n=0
  for _ in pairs(box) do n=n+1 end
  if n~=#box then return false end
  for _,letter in ipairs(box) do if not Mail.valid(letter) then return false end end
  return true
end

return Mail
