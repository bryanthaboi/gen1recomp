local Ribbons={count=80}

-- arm9 0x02018e34: fields 77-108 and 25-52 are single bits of the words at
-- +0x3c and +0x24 of the data, 120-139 of the words at +0x60.
local spans={{77,96,1},{97,97,0},{98,108,21},{25,25,32},{26,52,53},{120,139,33}}

function Ribbons.key(field)
  for _,span in ipairs(spans) do
    if field>=span[1] and field<=span[2] then return tostring(span[3]+field-span[1]) end
  end
end

return Ribbons
