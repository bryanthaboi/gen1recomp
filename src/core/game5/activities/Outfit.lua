-- IRBO Dress Up uses its own front sprite attachments. An outfit belongs
-- to one visit and never changes the party member or the player's Bag.
local Binary=require("src.import.gen5.Binary")
local bit=require("bit")
local Outfit={}
local unavailable="Missing or damaged Musical data. Please re-import Black."
local invalid="Invalid Musical performer."
-- Zero-based Prop IDs from the initial dressing exercise. Message bank 79
-- has three entries before the first Prop. No fan rewards are implied.
local props={28,63,8,48} -- Red Parasol, Cane, Square Glasses, Umber Belt
-- Overlay 112 +0x18b4 checks the mask at record +6 for each fitting
-- position. +0x1dac assigns markers 7..15 to those nine positions.
local masks={[7]=1,[8]=1,[9]=2,[10]=4,[11]=8,[12]=16,[13]=32,[14]=64,[15]=64}
local function number(n,max)
  return type(n)=="number" and n%1==0 and n>=0 and n<=max
end

local function block(cart,id,form)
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

local function read(cart,mon)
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
  for _,id in ipairs(props) do
    local mask=rows.u16(12*id+6)
    assert(bit.band(mask,127)~=0 and bit.band(mask,0xfd00)==0)
    outfit.props[#outfit.props+1]={id=id,mask=mask}
  end
  return outfit
end

function Outfit.new(cart,mon)
  if type(mon)~="table" or not number(mon.id,649) or mon.id==0
    or mon.form~=nil and not number(mon.form,63) then return nil,invalid end
  if mon.egg then return false end
  local ok,outfit,err=pcall(read,cart,mon)
  if not ok then return nil,unavailable end
  return outfit,err
end

function Outfit.position(outfit,id)
  if outfit.used[id] then return end
  for _,prop in ipairs(outfit.props) do
    if prop.id==id then
      for marker=7,15 do
        if outfit.slots[marker] and not outfit.placed[marker]
          and bit.band(prop.mask,masks[marker])~=0 then return marker end
      end
    end
  end
end

function Outfit.equip(outfit,id)
  local marker=Outfit.position(outfit,id)
  if not marker then return false end
  outfit.placed[marker],outfit.used[id]=id,true
  if marker==14 or marker==15 then outfit.hands[#outfit.hands+1]=id end
  outfit.count=outfit.count+1
  return true
end

return Outfit
