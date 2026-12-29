-- Ready-made words and sentences. Program +0x20534 to +0x20a00 and overlay
-- 110. A word is a number that runs through 13 message banks in turn.
local Binary=require("src.import.gen5.Binary")
local Phrases={archive="phrase_tables",art="a/0/4/3",blank=0xffff,groups=12,letters=27}

-- Program +0x9b7ac and +0x9b724: word banks and sentence banks.
local banks={284,286,287,285,149,150,151,152,153,154,155,148,156}
local sentences={94,96,99,93,98,95,97}

local function count(text,bank) return text:bank(bank).u16(2) end

-- Animated words are saved as 0x801 to 0x80a and named in bank 148.
local animated,shown,wide=0x800,148,84

function Phrases.picture(id) return id>animated and id<=animated+10 and id-animated or nil end

function Phrases.word(text,id)
  if id==Phrases.blank then return "" end
  if Phrases.picture(id) then return (text:get(shown,Phrases.picture(id)-1):gsub("^絵_","")) end
  id=id%2048
  for _,bank in ipairs(banks) do
    local n=count(text,bank)
    if id<n then return text:get(bank,id) end
    id=id-n
  end
  error("Missing Black word")
end

-- Draws a word and returns its width. Pictures are all the same size.
function Phrases.draw(g,id,x,y,style)
  local n=Phrases.picture(id)
  if not n then
    local word=Phrases.word(g.text,id)
    g.font:draw(word,x,y,style)
    return g.font:width(word)
  end
  local pictures=g.wordPictures
  if not pictures then
    local Animation=require("src.import.gen5.Animation")
    pictures={bank=assert(Animation.nanr(require("src.core.game4.UiArt").member(g.cart,Phrases.art,39)))}
    g.wordPictures=pictures
  end
  local frame=require("src.import.gen5.Animation").frame(pictures.bank,n-1,g.time*60)
  local cell=frame.cell_id
  pictures[cell]=pictures[cell] or require("src.core.game4.UiArt").cell(g.cart,Phrases.art,45,33,cell,1)
  love.graphics.setColor(1,1,1)
  pictures[cell](x,y)
  return wide
end

function Phrases.width(g,id) return Phrases.picture(id) and wide or g.font:width(Phrases.word(g.text,id)) end

function Phrases.first(text,bank)
  local at=0
  for _,b in ipairs(banks) do
    if b==bank then return at end
    at=at+count(text,b)
  end
end

function Phrases.sentence(text,kind,id) return text:get(assert(sentences[kind+1],"missing sentence type"),id) end

-- The last bank keeps one blank entry after its sentence.
function Phrases.sentences(text,kind)
  local n=count(text,sentences[kind+1])
  return kind==6 and 1 or n
end

function Phrases.slots(text,kind,id)
  local n=0
  for _ in Phrases.sentence(text,kind,id):gmatch("{011c:%d}") do n=n+1 end
  return n
end

-- A sentence with its words in place.
function Phrases.text(text,s)
  return (Phrases.sentence(text,s.kind,s.id):gsub("{011c:(%d)}",function(slot)
    return Phrases.word(text,s[tonumber(slot)+1])
  end))
end

local function each(bytes,fn)
  local r,at=Binary.reader(bytes),0
  while at<r.size and r.u16(at)~=0xffff do
    if r.u16(at)==0xfffe then
      local same={}
      for i=1,r.u16(at+2) do same[i]=r.u16(at+2+2*i) end
      fn(same[#same],same)
      at=at+4+2*#same
    else
      fn(r.u16(at),{r.u16(at)})
      at=at+2
    end
  end
end

-- Overlay 110 +0xb4, +0x120 and +0x180: seen Pokémon, moves once the game is
-- won, and the greetings learned from abroad. Pictures belong to a chat.
function Phrases.available(g,id)
  local text,p=g.text,g.player
  local kinds=count(text,284)
  if id<kinds then local seen=p.seen or {} return (seen[tostring(id)] or seen[id]) and true or false end
  local moves=Phrases.first(text,286)
  if id>=moves and id<moves+count(text,286) then return p.flags[0x960]==true end
  local abroad=id-Phrases.first(text,151)
  if abroad>=0 and abroad<=7 then return abroad==1 end
  local pictures=Phrases.first(text,148)
  return id<pictures or id>=pictures+count(text,148)
end

function Phrases.group(g,index,pictures)
  local out={}
  local first=pictures and Phrases.first(g.text,shown)
  each(g.cart:member(Phrases.archive,index),function(id,same)
    if first and id>=first and id<first+10 then out[#out+1]=animated+id-first+1
    elseif Phrases.available(g,same[1]) then out[#out+1]=id end
  end)
  -- The animated words come in their own order.
  if out[1] and Phrases.picture(out[1]) then table.sort(out) end
  return out
end

-- Overlay 110 +0x358 shows the first known word of a set.
function Phrases.letter(g,index)
  local out={}
  each(g.cart:member(Phrases.archive,Phrases.groups+index),function(_,same)
    for _,id in ipairs(same) do
      if Phrases.available(g,id) then out[#out+1]=id break end
    end
  end)
  return out
end

-- Program +0x209b0.
function Phrases.same(cart,a,b)
  if a==b then return true end
  local r,at=Binary.reader(cart:member(Phrases.archive,Phrases.groups+Phrases.letters+1)),0
  while at<r.size do
    local hitA,hitB
    local n=r.u16(at)
    for i=1,n do
      local id=r.u16(at+2*i)
      hitA,hitB=hitA or id==a,hitB or id==b
    end
    if hitA then return hitB==true end
    at=at+2+2*n
  end
  return false
end

function Phrases.answer(cart,index)
  return Binary.reader(cart:member(Phrases.archive,Phrases.groups+Phrases.letters)).u16(2*index)
end

-- Program +0xa6b4 and +0x202d8.
local initial={[0]={0,1,0x58f,0xffff},{1,0,0x5d2,0xffff},{2,0,0x5cd,0xffff},{3,0,0x667,0xffff},{2,13,0x573,0xffff}}
function Phrases.saved(p,slot)
  local services=require("src.core.game5.Services").care(p)
  local all=services.phrases or {}
  local t=all[tostring(slot)] or assert(initial[slot],"missing sentence")
  return {kind=t[1],id=t[2],t[3],t[4]}
end

function Phrases.save(p,slot,s)
  local services=require("src.core.game5.Services").care(p)
  services.phrases=services.phrases or {}
  services.phrases[tostring(slot)]={s.kind,s.id,s[1],s[2]}
end

function Phrases.valid(all)
  if all==nil then return true end
  if type(all)~="table" then return false end
  for slot,t in pairs(all) do
    if type(slot)~="string" or not slot:match("^[0-4]$") or type(t)~="table" then return false end
    for i,limit in ipairs({6,20,0xffff,0xffff}) do
      local n=t[i]
      if type(n)~="number" or n%1~=0 or n<0 or n>limit or i>2 and n~=0xffff and n>=0x800 then return false end
    end
  end
  return true
end

function Phrases.install(C)
  C[0x1ed]=function(s)
    local mode,a,b,dest=s:value(),s:word(),s:word(),s:word()
    s:write(dest,0)
    assert(mode<=5,"unsupported word entry")
    local start
    if mode<4 then start=Phrases.saved(s.g.player,mode+1)
    else start={Phrases.blank,Phrases.blank} end
    local result=require("src.core.game5.menu.Words").run(s.g,mode<4 and "sentence" or mode-3,start)
    if not result then return end
    if mode<4 then Phrases.save(s.g.player,mode+1,result) end
    s:write(a,result[1])
    s:write(b,mode==4 and 0 or result[2])
    s:write(dest,1)
  end
  -- Overlay 21 +0x4a23c: the words that open the Relocator.
  local passwords={{1472,1659},{1636,1719}}
  C[0x20c]=function(s)
    local kind,a,b,dest=s:value(),s:value(),s:value(),s:word()
    local want=passwords[kind]
    local ok=want and Phrases.same(s.g.cart,want[1],a%2048) and Phrases.same(s.g.cart,want[2],b%2048)
    s:write(dest,ok and 1 or 0)
  end
  -- Overlay 21 +0x4a568. The birthday question needs the date set in the DS.
  C[0x20d]=function(s)
    local all,question,hint,answer=s:value(),s:word(),s:word(),s:word()
    local r=math.random(all~=0 and 30 or 22)-1
    s:write(question,22+r)
    s:write(hint,53+r)
    s:write(answer,Phrases.answer(s.g.cart,r))
  end
end

return Phrases
