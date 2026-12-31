-- The species that a mod's species hatches from: the start of its evolutions.
-- Both DS generations keep seven rows of method, argument and target.
local function evolves(data,id)
  for at=1,37,6 do
    local method,_,_,_,low,high=data:byte(at,at+5)
    if high and method~=0 and low+high*256==id then return true end
  end
end

-- Stops at the first of the cartridge, 1 to last, which has a baby of its own.
return function(cart,path,id,added,last)
  local seen={}
  while id>last and not seen[id] do
    seen[id]=true
    local before
    for _,number in ipairs(added) do
      if not before and evolves(cart:member(path,number),id) then before=number end
    end
    for number=1,before and 0 or last do
      if evolves(cart:member(path,number),id) then before=number break end
    end
    id=before or id
  end
  return id
end
