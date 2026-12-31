-- IRBO Dress Up uses its own front sprite attachments. An outfit belongs
-- to one visit and never changes the party member or the player's Bag.
local Species = require("src.core.game5.Species")
local Binary=require("src.import.gen5.Binary")
local Records=require("src.core.game5.activities.MusicalRecords")
local bit=require("bit")
local Outfit={}
local unavailable="Missing or damaged Musical data. Please re-import Black."
local invalid="Invalid Musical performer."
-- Overlay 112 +0x18b4 checks the mask at record +6 for each fitting
-- position. +0x1dac assigns markers 7..15 to those nine positions.
local masks={[7]=1,[8]=1,[9]=2,[10]=4,[11]=8,[12]=16,[13]=32,[14]=64,[15]=64}
local function number(n,max)
  return type(n)=="number" and n%1==0 and n>=0 and n<=max
end

local function block(cart,id,form)
  id=Species.base(id)
  if form==0 then return id end
  local row=Binary.reader(cart:member("a/0/1/6",id))
  -- The same legacy form encoding accepted by battle/Data.
  if id==550 and form==2 or (id==585 or id==586) and (form==4 or form==6) then form=form/2 end
  if form>=row.u8(32) then return nil end
  -- ARM9 +0x15d58 normalizes temporary forms for the stage. The two
  -- egg blocks precede the extra sprites (ARM9 +0x2955c).
  if id==351 or id==421 or id==555 or id==648 or row.u8(33)>=128 then return id end
  return 652+row.u16(30)+form-1
end

local function read(cart,mon,owned)
  local index=block(cart,mon.id,mon.form or 0)
  if not index then return nil,invalid end
  local sprites=cart:archive("a/0/5/2")
  local items=cart:archive("a/0/4/5")
  assert(sprites.count==14285 and items.count==102)
  local r=Binary.reader(sprites.member(index*20+8))
  -- Overlay 112 +0x2cf8 skips the 56-byte part records before the
  -- attachment list. Multiple frames may refer to a single position.
  local first=4+56*r.u32(0)
  assert(first>4 and first<r.size and (r.size-first)%20==0 and (r.size-first)/20<=256)
  local slots,hasPosition={},false
  for at=first,r.size-1,20 do
    local marker=r.u32(at+4)
    assert(marker==4 or marker==5 or masks[marker])
    slots[marker]=true
    if marker>=7 then hasPosition=true end
  end
  assert(slots[4] and slots[5] and hasPosition)
  local rows=Binary.reader(items.member(101))
  assert(rows.size==3000)
  local outfit={slots=slots,props={},placed={},used={},hands={},count=0}
  for _,id in ipairs(owned) do
    local mask=rows.u16(12*id+6)
    assert(bit.band(mask,127)~=0 and bit.band(mask,0xfd00)==0)
    outfit.props[#outfit.props+1]={id=id,mask=mask}
  end
  return outfit
end

function Outfit.new(cart,mon,owned)
  if type(mon)~="table" or not Species.stored(mon.id)
    or mon.form~=nil and not number(mon.form,63) then return nil,invalid end
  if mon.egg then return false end
  local ok,outfit,err=pcall(read,cart,mon,owned or Records.owned())
  if not ok then return nil,unavailable end
  return outfit,err
end

-- Markers this Prop can hang on, whether or not they are taken.
function Outfit.fits(outfit,id)
  local list={}
  for _,prop in ipairs(outfit.props) do
    if prop.id==id then
      for marker=7,15 do
        if outfit.slots[marker] and bit.band(prop.mask,masks[marker])~=0 then list[#list+1]=marker end
      end
    end
  end
  return list
end

function Outfit.position(outfit,id)
  if outfit.used[id] then return end
  for _,marker in ipairs(Outfit.fits(outfit,id)) do
    if not outfit.placed[marker] then return marker end
  end
end

local function recount(outfit)
  outfit.used,outfit.hands,outfit.count={},{},0
  for marker=7,15 do
    local id=outfit.placed[marker]
    if id then
      outfit.used[id],outfit.count=true,outfit.count+1
      if marker>=14 then outfit.hands[#outfit.hands+1]=id end
    end
  end
end

function Outfit.remove(outfit,id)
  for marker,worn in pairs(outfit.placed) do
    if worn==id then
      outfit.placed[marker]=nil
      recount(outfit)
      return marker
    end
  end
end

-- A Prop is unique. Placing it again moves it, and a Prop already on the
-- marker goes back to the case.
function Outfit.place(outfit,id,marker)
  for _,fit in ipairs(Outfit.fits(outfit,id)) do
    if fit==marker then
      Outfit.remove(outfit,id)
      outfit.placed[marker]=id
      recount(outfit)
      return true
    end
  end
  return false
end

function Outfit.equip(outfit,id)
  local marker=Outfit.position(outfit,id)
  return marker~=nil and Outfit.place(outfit,id,marker)
end

return Outfit
