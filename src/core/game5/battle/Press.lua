-- A pressed button of the battle's Bag and party screens shows its second look for
-- five frames, then its first until the page changes: overlay 197 0x0220bf40,
-- overlay 198 0x0220b7ac. Leaving either screen, or opening one from the
-- commands, darkens the old page first.
local Press={}
local down=5/60
local whole={sack=11/60,roster=13/60}
-- The first dark tick, the ticks for each step, the black one and the end.
local leaving={from=5,black=12,back=24}
local opening={from=19,black=33,back=40}

-- How far the touched command turns white, by tick.
local lighter={[4]=1/8,[5]=2/8,[6]=3/8,[7]=4/8,[8]=4/8,[9]=3/8,[10]=2/8,[11]=1/8}

local function snapshot(b,field,page)
  return setmetatable({[field]=page,mode=b.mode,cursor=b.cursor,showCursor=false,learning=b.learning or false,
    candidate=b.candidate or false,targeting=b.targeting or false,canBack=b.canBack or false},{__index=b})
end

-- Keeps the page as it is now. field names its state in b, button the one pressed.
function Press.start(b,field,button)
  local page={}
  for key,value in pairs(b[field]) do page[key]=value end
  page.line=nil
  b.touch={at=b.age or 0,page=page,button=button,whole=whole[field],screen=snapshot(b,field,page)}
end

-- The screen itself closes with the press. The Ball is there after the black and
-- opens to the commands, eight ticks that end at the 50th.
function Press.leave(b,commands)
  local touch=b.touch
  if touch and touch.page and touch.at==(b.age or 0) then
    touch.fade,touch.whole=leaving,(commands and 50 or leaving.back)/60
    b.panel=commands and -42 or 0
  end
end

function Press.enter(b)
  b.touch={at=b.age or 0,fade=opening,whole=opening.back/60,screen=snapshot(b,"panel",8)}
end

local function age(b)
  local touch=b.touch
  if not touch then return end
  local t=(b.age or 0)-touch.at
  if t<0 or t>=touch.whole-1e-6 then b.touch=nil return end
  return t
end

-- Keys do nothing while a screen opens or closes.
function Press.busy(b) return age(b)~=nil and b.touch.fade~=nil end

-- The battle to draw while a press lasts, or nothing.
function Press.screen(b)
  local t=age(b)
  if not t then return end
  local touch=b.touch
  if touch.page then touch.page.pressed=t<down-1e-6 and touch.button or nil end
  if touch.fade==opening then touch.screen.light=lighter[math.floor(t*60+1e-6)] or 0 end
  if touch.fade and t*60>=touch.fade.black-1e-6 then return end
  return touch.screen
end

-- How dark the lower screen is, 0 to 1.
function Press.shade(b)
  local t=age(b)
  local fade=t and b.touch.fade
  if not fade then return 0 end
  t=math.floor(t*60+1e-6)
  if t<fade.from then return 0 end
  if t<fade.black then
    local step=fade==opening and 2 or 1
    return math.floor((t-fade.from)/step+1)*step/(fade.black-fade.from+step)
  end
  if fade==leaving then return t<fade.back and 1 or 0 end
  return math.max(0,1-(t-fade.black)/(fade.back-fade.black))
end

return Press
