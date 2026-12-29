-- A pressed button of the battle's Bag and party screens shows its second look for
-- five frames and its first for two before the page changes: overlay 197 0x0220bf40,
-- overlay 198 0x0220b7ac.
local Press={}
local down,whole=5/60,7/60

-- Keeps the page as it is now. field names its state in b, button the one pressed.
function Press.start(b,field,button)
  local page={}
  for key,value in pairs(b[field]) do page[key]=value end
  page.line=nil
  b.touch={at=b.age or 0,page=page,button=button,
    screen=setmetatable({[field]=page,mode=b.mode,cursor=b.cursor,showCursor=false,learning=b.learning or false,
      candidate=b.candidate or false,targeting=b.targeting or false},{__index=b})}
end

-- The battle to draw while a press lasts, or nothing.
function Press.screen(b)
  local touch=b.touch
  if not touch then return end
  local age=(b.age or 0)-touch.at
  if age<0 or age>=whole-1e-6 then b.touch=nil return end
  touch.page.pressed=age<down-1e-6 and touch.button or nil
  return touch.screen
end

return Press
