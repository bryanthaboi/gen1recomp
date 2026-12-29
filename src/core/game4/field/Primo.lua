-- Primo's passwords (primo_password.c). The places of four words in his list
-- hold the player's ID number, a check and what he gives.
local bit=require("bit")
local Binary=require("src.import.gen5.Binary")
local Primo={}

-- Moves the bits of a list of bytes to the right, the last one to the front.
local function rotate(bytes,count,by)
  for _=1,by do
    local carry=bytes[count]%2
    for i=count,2,-1 do bytes[i]=bit.rshift(bytes[i],1)+bytes[i-1]%2*128 end
    bytes[1]=bit.rshift(bytes[1],1)+carry*128
  end
end

-- What a password stands for, 0 to 15, or nil if it isn't this player's.
function Primo.read(cart,trainerId,words)
  local list=cart:member("a/2/1/2",0)
  local r,count=Binary.reader(list),math.floor(#list/4)
  local places,b={},{}
  for i,word in ipairs(words) do
    for at=0,count-1 do if r.u32(4*at)==word then places[i]=at;break end end
    if not places[i] then return end
    b[i]=i==1 and places[1] or (places[i]-places[i-1])%count
    if b[i]>255 then return end
  end
  rotate(b,4,5)
  local mask=bit.bor(bit.rshift(b[4],4),bit.band(b[4],0xf0))
  for i=1,3 do b[i]=bit.bxor(b[i],mask) end
  rotate(b,3,b[4]%16)
  b[2],b[3]=bit.bxor(b[2],b[1]),bit.bxor(b[3],b[1])
  if trainerId==b[2]*256+b[3] and math.floor(b[1]/16)==6 and b[4]==(b[1]+b[2])*b[3]%256 then return b[1]%16 end
end

return Primo
