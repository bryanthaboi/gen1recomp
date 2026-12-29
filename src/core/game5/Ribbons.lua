local Ribbons={count=80}

-- arm9 0x02018e34: fields 77-108 and 25-52 are single bits of the words at
-- +0x3c and +0x24 of the data, 120-139 of the words at +0x60.
local spans={{77,96,1},{97,97,0},{98,108,21},{25,25,32},{26,52,53},{120,139,33}}

function Ribbons.key(field)
  for _,span in ipairs(spans) do
    if field>=span[1] and field<=span[2] then return tostring(span[3]+field-span[1]) end
  end
end

-- Overlay 131 0x021dc2f8: the field, a/0/7/8 picture, palette and kind of
-- each Ribbon in the order of the Summary. Text bank 170 names them.
Ribbons.order={
  {97,24,0,0},{25,25,0,0},{77,16,0,1},{78,17,0,1},{79,18,0,1},{80,19,0,1},{81,16,1,1},{82,17,1,1},
  {83,18,1,1},{84,19,1,1},{85,16,2,1},{86,17,2,1},{87,18,2,1},{88,19,2,1},{89,16,3,1},{90,17,3,1},
  {91,18,3,1},{92,19,3,1},{93,16,4,1},{94,17,4,1},{95,18,4,1},{96,19,4,1},{120,20,0,1},{121,21,0,1},
  {122,22,0,1},{123,23,0,1},{124,20,1,1},{125,21,1,1},{126,22,1,1},{127,23,1,1},{128,20,2,1},{129,21,2,1},
  {130,22,2,1},{131,23,2,1},{132,20,3,1},{133,21,3,1},{134,22,3,1},{135,23,3,1},{136,20,4,1},{137,21,4,1},
  {138,22,4,1},{139,23,4,1},{98,54,0,2},{99,55,0,2},{26,56,0,2},{27,57,0,2},{28,58,0,2},{29,59,0,2},
  {30,60,0,2},{31,61,0,2},{100,26,1,3},{101,27,2,3},{32,28,2,3},{33,29,0,3},{34,30,1,3},{35,31,2,3},
  {36,32,3,3},{37,33,0,3},{38,34,2,3},{39,35,1,3},{40,36,3,3},{41,37,0,3},{42,38,0,3},{43,39,1,3},
  {45,40,0,3},{105,41,3,4},{106,41,4,4},{107,42,0,4},{108,42,1,4},{51,43,1,4},{52,44,0,4},{44,45,3,4},
  {47,46,2,4},{48,47,2,4},{49,48,1,4},{50,49,0,4},{102,50,3,4},{103,51,3,4},{104,52,1,4},{46,53,1,4},
}

function Ribbons.held(mon)
  local list={}
  if not mon.ribbons then return list end
  local seen={}
  for i,row in ipairs(Ribbons.order) do
    if mon.ribbons[Ribbons.key(row[1])] then
      local kind=row[4]
      seen[kind]=(seen[kind] or 0)+1
      list[#list+1]={index=i-1,picture=row[2],palette=row[3],kind=kind,number=seen[kind]}
    end
  end
  return list
end

return Ribbons
