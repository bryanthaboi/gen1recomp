-- Seven single trainers of a DS game that carry a Full Restore, and one double.
local function find(cart,path,item,single,double)
  local out={}
  for id=1,cart:archive(path).count-1 do
    local row=cart:member(path,id)
    if row:byte(4)>0 and row:byte(5)+row:byte(6)*256==item and single(row) then out[#out+1]=id end
    if #out==7 then break end
  end
  assert(#out==7,"not enough trainers")
  for id=1,cart:archive(path).count-1 do
    local row=cart:member(path,id)
    if row:byte(4)==2 and double(row) then out[8]=id break end
  end
  return out
end

return {
  heartgold=function(cart) return find(cart,"a/0/5/5",23,function(row) return row:byte(17)~=2 end,
    function(row) return row:byte(17)==2 end) end,
  black=function(cart) return find(cart,"a/0/9/2",23,function(row) return row:byte(3)==0 end,
    function(row) return row:byte(3)==1 end) end,
}
