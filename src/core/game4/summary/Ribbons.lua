-- The 80 Ribbons (ribbon.c): a picture and one of five palettes in a/0/3/9,
-- and a name and a description in text bank 424.
local Ribbons = {path="a/0/3/9",colors=136,bank=424}
local palettes="00001111222233334444".."00121343401"
local late="000000201230213001300311010"

-- number counts from zero. A record has them by number.
function Ribbons.of(record)
  local list={}
  for number=0,79 do
    if record.ribbons and record.ribbons[tostring(number)]==true then list[#list+1]=number end
  end
  return list
end

function Ribbons.picture(number)
  if number==0 then return 72,0 end
  if number<=20 then return 73+(number-1)%4,tonumber(palettes:sub(number,number)) end
  if number<=31 then
    return ({78,77,79,80,81,81,81,82,82,83,83})[number-20],tonumber(palettes:sub(number,number))
  end
  if number==32 then return 88,0 end
  if number<=52 then return 89+(number-33)%4,math.floor((number-33)/4) end
  return number+40,tonumber(late:sub(number-52,number-52))
end

-- What one of the ten event Ribbons says is up to the event that gave it. The
-- save remembers that once for everyone, by these numbers from 0: a line of
-- the bank from 146.
function Ribbons.event(number)
  return number>=25 and number<=27 and number-25 or number>=73 and number-66 or nil
end

-- told is Profile's eventRibbons.
function Ribbons.description(number,told)
  if number<=24 then return 80+number end
  local event=Ribbons.event(number)
  if event then return 146+(told and told[tostring(event)] or 0) end
  return ({[28]=178,[29]=190,[30]=191,[31]=178})[number] or number+73
end

return Ribbons
