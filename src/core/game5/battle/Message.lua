-- The battle's message box, in frames. A line prints at the text speed,
-- then every wait after its last letter is the same at any speed.
local Message={opening=8,next=85,action=95,ball=86,exp=87,earn=105,panel=181,menu=17,struck=10,faint=86,own=30,settle=15,fade=5}
local pace={4,2,0.5}

function Message.rate(speed) return 60/pace[speed or 2] end

-- When the last letter appears, counted from the first.
function Message.length(text,speed)
  local count=0
  for _ in text:gsub("\n",""):gmatch("[\1-\127\194-\244][\128-\191]*") do count=count+1 end
  return math.floor(math.max(0,count-1)*pace[speed or 2])
end

-- The age of the first letter in seconds and the strength of the box.
function Message.look(b)
  local clock=(b.elapsed+(b.effect and b.effect.lead or 0))*60
  local alpha=b.opened>0 and math.min(1,(clock+1)/(b.opened-1)) or 1
  if b.effect and b.effect.lead then
    alpha=math.min(alpha,(b.closing-b.elapsed*60)/Message.fade)
  end
  return (clock-b.opened)/60,math.max(0,alpha)
end

-- Held buttons print at the fast speed.
function Message.hurry(b,dt)
  local slow=pace[b.p.speed or 2]/pace[3]
  local lead=b.effect and b.effect.lead or 0
  local left=b.printed-(b.elapsed+lead)
  if left<=dt then return 0 end
  return math.min((slow-1)*dt,left-dt)
end

return Message
