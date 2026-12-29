-- Only compatibility mode marshals the checked records into a wire batch.
local ffi=require("ffi")
local Reader=require("src.core.game5.offline.Donor")
local Donor={limit=Reader.limit,read=Reader.read}

local function number(n,lo,hi,label)
  if type(n)~="number" or n%1~=0 or n<lo or n>hi then
    error(label or "Invalid Pokémon data.",0)
  end
  return n
end

-- Reset the whole array even for an empty batch. Only a deliberate
-- confirmation gets a one-frame donor_action, never a previous offer.
function Donor.write(req,selection,score)
  req.donor_action,req.donor_count,req.donor_score=0,0,0
  ffi.fill(req.donor,ffi.sizeof(req.donor))
  number(#selection,0,6)
  local seen={}
  for i,row in ipairs(selection) do
    assert(row.record and not seen[row.key])
    seen[row.key]=true
    local dst=req.donor[i-1]
    for k,v in pairs(row.record) do
      if type(v)=="table" then
        for j,c in ipairs(v) do dst[k][j-1]=c end
      else dst[k]=v end
    end
  end
  req.donor_score=number(score or 0,0,65535)
  req.donor_count=#selection
  req.donor_action=1
end

return Donor
